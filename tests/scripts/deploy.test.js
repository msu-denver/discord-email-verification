import { spawnSync } from 'node:child_process';
import { chmodSync, existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, describe, expect, it } from 'vitest';

const DIGEST = `sha256:${'a'.repeat(64)}`;
const REPO = '123456789012.dkr.ecr.us-east-1.amazonaws.com/c3-lab/bot';
const ROLE = 'arn:aws:iam::123456789012:role/discord-bot-bootstrap-gha-deploy-role';

let dir;
let calls;

// Puts a fake command first on PATH that records its arguments.
function stub(name, body = '') {
  const file = join(dir, name);
  writeFileSync(file, `#!/usr/bin/env bash\necho "${name} $*" >> "${calls}"\n${body}\n`);
  chmodSync(file, 0o755);
}

function run(script, env = {}, args = []) {
  return spawnSync('bash', [script, ...args], {
    encoding: 'utf8',
    env: { PATH: `${dir}:${process.env.PATH}`, ...env },
  });
}

const recorded = () => (existsSync(calls) ? readFileSync(calls, 'utf8') : '');

beforeEach(() => {
  dir = mkdtempSync(join(tmpdir(), 'deploy-scripts-'));
  calls = join(dir, 'calls.log');
});

afterEach(() => rmSync(dir, { recursive: true, force: true }));

describe('check-deploy-role.sh', () => {
  const script = 'scripts/build/check-deploy-role.sh';

  it("accepts the bot's deploy role", () => {
    expect(run(script, { DEPLOY_ROLE_ARN: ROLE, ECR_REPOSITORY_URI: REPO }).status).toBe(0);
  });

  it.each([
    ['a missing role', ''],
    ['another role', 'arn:aws:iam::123456789012:role/other-gha-deploy'],
    ['the same name in another account', ROLE.replace('123456789012', '210987654321')],
    ['a longer name', `${ROLE}-2`],
    ['a role under a path', ROLE.replace('role/', 'role/x/')],
  ])('rejects %s', (_, arn) => {
    expect(run(script, { DEPLOY_ROLE_ARN: arn, ECR_REPOSITORY_URI: REPO }).status).not.toBe(0);
  });
});

describe('push-to-ecr.sh', () => {
  const script = 'scripts/build/push-to-ecr.sh';
  const image = `${REPO}:main-abc1234`;

  it('reports the digest for this repository only', () => {
    stub('docker', `[[ $1 == image ]] && printf '%s\\n' "other/repo@sha256:${'b'.repeat(64)}" "${REPO}@${DIGEST}"; exit 0`);
    const output = join(dir, 'output');
    const result = run(script, { IMAGE: image, GITHUB_OUTPUT: output });
    expect(result.status).toBe(0);
    expect(recorded()).toContain(`docker push ${image}`);
    expect(readFileSync(output, 'utf8')).toBe(`image_ref=main-abc1234@${DIGEST}\n`);
  });

  it('fails when the push left no digest', () => {
    stub('docker');
    expect(run(script, { IMAGE: image }).status).not.toBe(0);
  });
});

describe('deploy-to-ec2.sh', () => {
  const script = 'scripts/build/deploy-to-ec2.sh';
  const env = { AWS_REGION: 'us-east-1', EC2_INSTANCE_ID: 'i-0123' };

  it('sends the exact image to the instance', () => {
    stub('aws', 'case "$2" in send-command) echo cmd-1;; *) echo Success;; esac');
    const result = run(script, { ...env, IMAGE_REF: `main-abc1234@${DIGEST}` });
    expect(result.status).toBe(0);
    expect(recorded()).toContain(`/usr/local/bin/deploy.sh main-abc1234@${DIGEST} 2>&1`);
  });

  it.each([
    ['no image', ''],
    ['a tag without a digest', 'main-abc1234'],
    ['latest', 'latest'],
    ['shell text', `main-abc1234;id@${DIGEST}`],
  ])('refuses %s before calling AWS', (_, ref) => {
    stub('aws');
    expect(run(script, { ...env, IMAGE_REF: ref }).status).not.toBe(0);
    expect(recorded()).toBe('');
  });
});

describe('deploy.sh on the instance', () => {
  it('stops without an image and leaves the container alone', () => {
    stub('aws');
    stub('docker');
    const result = run('scripts/ec2/deploy.sh', {
      AWS_REGION: 'us-east-1',
      ECR_REPOSITORY_URI: REPO,
      SSM_PARAMETER_PATH_PREFIX: '/x',
      CLOUDWATCH_LOG_GROUP: '/x',
      CONTAINER_NAME: 'x',
    });
    expect(result.status).not.toBe(0);
    expect(result.stderr).toContain('usage: deploy.sh');
    expect(recorded()).toBe('');
  });

  it('runs the same commands as the CloudFormation copy', () => {
    // The copies differ only in comments, blank lines and progress messages.
    const commands = (text) => text
      .split('\n')
      .map((line) => line.trim())
      .filter((line) => line && !/^(#|echo |PARAM_COUNT=)/.test(line));
    const template = readFileSync('infrastructure/app.yaml', 'utf8');
    const [, body] = template.match(/^ +DeployScriptBody: \|\n((?: {14}.*\n|\s*\n)+)/m);
    const source = commands(readFileSync('scripts/ec2/deploy.sh', 'utf8'));
    expect(source.length).toBeGreaterThan(30);
    expect(commands(body)).toEqual(source);
  });
});
