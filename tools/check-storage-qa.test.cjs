'use strict';

const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const path = require('node:path');
const { test } = require('node:test');
const { checkStorageQa } = require('./check-storage-qa.cjs');

const saved = elapsedMs => ({ result: 'saved', elapsedMs, integrity: [] });
const failed = () => ({ result: 'failed', elapsedMs: null, integrity: [] });

function runData() {
    return {
        bright: Array.from({ length: 40 }, () => saved(1000)),
        backlit: Array.from({ length: 30 }, () => saved(1200)),
        lowLight: Array.from({ length: 30 }, () => saved(1600)),
    };
}

test('accepts 99 verified saves and rejects 98', () => {
    const input = runData();
    input.bright[0] = failed();

    const atThreshold = checkStorageQa(input);
    assert.equal(atThreshold.pass, true);
    assert.equal(atThreshold.attempts, 100);
    assert.deepEqual(atThreshold.attemptsByScene, { bright: 40, backlit: 30, lowLight: 30 });
    assert.equal(atThreshold.reportedSaves, 99);
    assert.equal(atThreshold.successfulSaves, 99);
    assert.equal(atThreshold.successRatePercent, 99);

    input.lowLight[0] = failed();
    const belowThreshold = checkStorageQa(input);
    assert.equal(belowThreshold.pass, false);
    assert.deepEqual(belowThreshold.checks, { successRate: false, integrity: true, saveTimeP95: true });
});

test('uses inclusive 2000 ms nearest-rank p95 on verified saves', () => {
    for (const failedAttempts of [0, 1]) {
        const input = runData();
        if (failedAttempts) input.bright[0] = failed();
        const slowTail = 5 - failedAttempts;
        input.lowLight.splice(0, slowTail, ...Array.from({ length: slowTail }, () => saved(8000)));
        input.backlit[0] = saved(2000);

        const atThreshold = checkStorageQa(input);
        assert.equal(atThreshold.saveTimeP95Ms, 2000);
        assert.equal(atThreshold.pass, true);

        input.backlit[0] = saved(2001);
        const overThreshold = checkStorageQa(input);
        assert.equal(overThreshold.saveTimeP95Ms, 2001);
        assert.equal(overThreshold.pass, false);
        assert.equal(overThreshold.checks.saveTimeP95, false);
    }
});

test('rejects each integrity incident even with 99 verified saves', () => {
    for (const issue of ['lost', 'duplicate', 'corrupt']) {
        const input = runData();
        input.backlit[0] = { result: 'saved', elapsedMs: null, integrity: [issue] };

        const result = checkStorageQa(input);
        assert.equal(result.pass, false);
        assert.equal(result.reportedSaves, 100);
        assert.equal(result.successfulSaves, 99);
        assert.equal(result.integrityIncidents[issue], 1);
        assert.deepEqual(result.checks, { successRate: true, integrity: false, saveTimeP95: true });
    }

    const input = runData();
    input.backlit[0] = { result: 'saved', elapsedMs: 3000, integrity: ['duplicate', 'corrupt'] };
    const result = checkStorageQa(input);
    assert.deepEqual(result.integrityIncidents, { lost: 0, duplicate: 1, corrupt: 1 });
    assert.equal(result.successfulSaves, 99);
});

test('reports no p95 when no save is verified', () => {
    const input = runData();
    for (const scene of Object.keys(input)) input[scene] = input[scene].map(failed);

    const result = checkStorageQa(input);
    assert.equal(result.pass, false);
    assert.equal(result.saveTimeP95Ms, null);
    assert.equal(result.checks.saveTimeP95, false);
});

test('rejects an incorrect scene mix even when the total is 100', () => {
    const input = runData();
    input.backlit.push(input.bright.pop());
    assert.throws(() => checkStorageQa(input), /bright.*40회/);
});

test('rejects unknown fields and incomplete or inconsistent measurements', () => {
    const input = runData();
    assert.throws(() => checkStorageQa({ ...input, note: 'redact-me' }), /bright, backlit, lowLight/);
    for (const row of [
        { ...saved(1000), photo: 'redact-me' },
        { result: 'saved', integrity: [] },
        saved(null),
        saved(-1),
        saved('1000'),
        saved(Infinity),
        { ...failed(), elapsedMs: 1000 },
        { ...failed(), integrity: ['lost'] },
        { ...saved(1000), integrity: ['duplicate', 'duplicate'] },
        { ...saved(1000), integrity: ['unknown'] },
    ]) {
        input.lowLight[0] = row;
        assert.throws(() => checkStorageQa(input), /lowLight 1번째/);
    }
});

test('CLI distinguishes passing, failing, and invalid results', () => {
    const cli = path.join(__dirname, 'check-storage-qa.cjs');
    const run = input => spawnSync(process.execPath, [cli], { input, encoding: 'utf8' });
    const input = runData();
    const passed = run(JSON.stringify(input));
    assert.equal(passed.status, 0);
    assert.equal(JSON.parse(passed.stdout).pass, true);

    input.bright[0] = failed();
    input.bright[1] = failed();
    const failedRun = run(JSON.stringify(input));
    assert.equal(failedRun.status, 1);
    assert.equal(JSON.parse(failedRun.stdout).pass, false);

    for (const malformed of ['', 'redact-me', JSON.stringify({ ...input, photo: 'redact-me' })]) {
        const invalid = run(malformed);
        assert.equal(invalid.status, 2);
        assert.equal(invalid.stdout, '');
        assert.notEqual(invalid.stderr, '');
        assert.doesNotMatch(invalid.stderr, /redact-me/);
    }
});

test('response CLI checks each coaching condition independently at nearest rank 19', () => {
    const run = (data, flag = '--response') => spawnSync(process.execPath,
        [path.join(__dirname, 'check-storage-qa.cjs'), flag],
        { input: JSON.stringify(data), encoding: 'utf8' });
    const data = { coachOn: [4000, 2000, ...Array(18).fill(950)], coachOff: Array(20).fill(900) };
    const result = run(data);
    assert.equal(result.status, 0);
    assert.deepEqual(JSON.parse(result.stdout).p95Ms, { coachOn: 2000, coachOff: 900 });
    data.coachOn[1] = 2001;
    assert.equal(run(data).status, 1);
    assert.equal(run({ coachOn: data.coachOff, coachOff: data.coachOn }).status, 1);
    assert.equal(run(data, '--unknown').status, 2);
    for (const value of [null, -1, '900']) {
        data.coachOn[1] = value;
        assert.equal(run(data).status, 2);
    }
    data.coachOn = Array(19).fill(900);
    assert.equal(run(data).status, 2);
    assert.equal(run({ coachOn: data.coachOff }).status, 2);
});
