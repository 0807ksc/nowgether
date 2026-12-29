'use strict';

const { readFileSync } = require('node:fs');

const REQUIRED_ATTEMPTS = { bright: 40, backlit: 30, lowLight: 30 };
const INTEGRITY_ISSUES = ['lost', 'duplicate', 'corrupt'];
const MIN_SUCCESSFUL_SAVES = 99;
const MAX_P95_MS = 2000;

function hasKeys(value, keys) {
    return value !== null && typeof value === 'object' && !Array.isArray(value)
        && Object.keys(value).length === keys.length
        && keys.every(key => Object.hasOwn(value, key));
}

function checkStorageQa(input) {
    const scenes = Object.keys(REQUIRED_ATTEMPTS);
    if (!hasKeys(input, scenes)) {
        throw new Error('입력에는 bright, backlit, lowLight만 있어야 합니다.');
    }

    const durations = [];
    const incidents = { lost: 0, duplicate: 0, corrupt: 0 };
    let reportedSaves = 0;

    for (const scene of scenes) {
        const rows = input[scene];
        if (!Array.isArray(rows) || rows.length !== REQUIRED_ATTEMPTS[scene]) {
            throw new Error(`${scene} 촬영 기록은 ${REQUIRED_ATTEMPTS[scene]}회여야 합니다.`);
        }

        for (const [index, row] of rows.entries()) {
            const location = `${scene} ${index + 1}번째 촬영`;
            if (!hasKeys(row, ['result', 'elapsedMs', 'integrity'])
                || !['saved', 'failed'].includes(row.result)
                || !Array.isArray(row.integrity)
                || !row.integrity.every(issue => INTEGRITY_ISSUES.includes(issue))
                || new Set(row.integrity).size !== row.integrity.length) {
                throw new Error(`${location}의 결과 또는 무결성 기록 형식이 올바르지 않습니다.`);
            }

            const hasDuration = Number.isFinite(row.elapsedMs) && row.elapsedMs >= 0;
            if (row.result === 'failed') {
                if (row.elapsedMs !== null || row.integrity.length !== 0) {
                    throw new Error(`${location}의 저장 실패는 elapsedMs가 null이고 integrity가 빈 배열이어야 합니다.`);
                }
                continue;
            }

            if (!hasDuration && (row.elapsedMs !== null || row.integrity.length === 0)) {
                throw new Error(`${location}의 저장 시간은 0 이상의 밀리초여야 합니다.`);
            }
            reportedSaves++;
            for (const issue of row.integrity) {
                incidents[issue]++;
            }
            if (row.integrity.length === 0) {
                durations.push(row.elapsedMs);
            }
        }
    }

    const attempts = scenes.reduce((total, scene) => total + input[scene].length, 0);
    durations.sort((a, b) => a - b);
    // Nearest rank, counting only saves that passed integrity verification.
    const p95 = durations[Math.ceil(durations.length * 0.95) - 1] ?? null;

    const checks = {
        successRate: durations.length >= MIN_SUCCESSFUL_SAVES,
        integrity: Object.values(incidents).every(count => count === 0),
        saveTimeP95: p95 !== null && p95 <= MAX_P95_MS,
    };

    return {
        pass: Object.values(checks).every(Boolean),
        attempts,
        attemptsByScene: { ...REQUIRED_ATTEMPTS },
        reportedSaves,
        successfulSaves: durations.length,
        successRatePercent: durations.length * 100 / attempts,
        integrityIncidents: incidents,
        saveTimeP95Ms: p95,
        checks,
    };
}

function checkResponseQa(input) {
    const modes = ['coachOn', 'coachOff'];
    if (!hasKeys(input, modes)) {
        throw new Error('응답성 기록에는 coachOn, coachOff만 있어야 합니다.');
    }
    const p95Ms = {};
    for (const mode of modes) {
        const times = input[mode];
        if (!Array.isArray(times) || times.length !== 20 ||
            !times.every(ms => Number.isFinite(ms) && ms >= 0)) {
            throw new Error(`${mode}에 0 이상의 밀리초 측정값 20개가 필요합니다.`);
        }
        p95Ms[mode] = [...times].sort((a, b) => a - b)[Math.ceil(times.length * 0.95) - 1];
    }
    return { pass: modes.every(mode => p95Ms[mode] <= MAX_P95_MS), p95Ms };
}

function run() {
    const args = process.argv.slice(2);
    if (args.length > 1 || (args.length === 1 && args[0] !== '--response')) {
        console.error('사용법: node tools/check-storage-qa.cjs [--response]');
        return 2;
    }
    let input;
    try {
        input = JSON.parse(readFileSync(0, 'utf8'));
    } catch {
        console.error('표준 입력에서 유효한 JSON을 읽을 수 없습니다.');
        return 2;
    }

    let result;
    try {
        result = args.length ? checkResponseQa(input) : checkStorageQa(input);
    } catch (error) {
        console.error(error.message);
        return 2;
    }
    console.log(JSON.stringify(result, null, 2));
    return result.pass ? 0 : 1;
}

if (require.main === module) {
    process.exitCode = run();
}

module.exports = { checkStorageQa };
