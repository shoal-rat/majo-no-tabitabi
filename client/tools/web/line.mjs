// Files of known length over a line that may break, stall or crawl. The browser edition and the
// installer download on the landing page share these rules. client/docs/systems/web.md has the reasons.

// HTTP/2 puts all requests on one connection. Long-distance lines drop such connections without
// closing them, and each new one turns out fast or slow. Chromium keeps requests without
// credentials on a connection of their own, so there are two lanes for all files of a load.
// `beat` is a lane's last sign of life, `pace` its bytes per ms, 0 for unknown or silent.
export function connect(slots = 4, {quiet = 5000, tries = 4, backoff = 1000} = {}) {
    const lanes = ['same-origin', 'omit'].map(credentials =>
        ({credentials, jobs: new Set(), beat: 0, pace: 0, since: 0, got: 0}));
    return {lanes, slots, workers: slots + 2, quiet, tries, backoff};
}

// The better lane is as busy as it would be alone. The other one only carries what is left,
// so a crawling connection never holds up a good one. A piece changes sides after a try without
// a byte, or if nobody knows better.
function choose({lanes: [a, b], slots}, {lane, idle}) {
    const pace = l => l === lane && idle ? 0 : l.pace;
    const [good, other] = b && (pace(b) > pace(a) || (pace(b) === pace(a) && lane === a)) ? [b, a] : [a, b];
    return other && good.jobs.size >= slots ? other : good;
}

function measure(lane, now, quiet) {
    const pace = lane.got / Math.max(now - lane.since, quiet / 25);
    lane.pace = lane.pace ? (lane.pace + pace) / 2 : pace;
    lane.since = now;
    lane.got = 0;
}

const lost = () => { throw Object.assign(Error('No answer'), {line: true}); };
const wrong = () => { throw Object.assign(Error('Wrong length'), {wrong: true}); };

// One request for whatever is still missing. Bytes count as soon as they arrive. However the
// request ends, they stay in place and the next one starts behind them.
async function request(url, piece, {lanes, slots, quiet}, signal, report) {
    const {data, lane} = piece, length = data.byteLength, have = piece.at;
    const other = lanes.find(l => l !== lane);
    const abort = new AbortController();
    const cancel = () => abort.abort();
    signal.addEventListener('abort', cancel, {once: true});
    // A browser gives up a dead connection 10 to 13 seconds after it was asked for something new,
    // and never if it is not asked. So the third try waits longer, and each one after that.
    const patience = quiet * (piece.idle < 2 ? 1 : Math.min(piece.idle + 1, 6));
    let last = performance.now(), since = last, fresh = false;
    if (!lane.jobs.size) lane.since = lane.got = 0;
    lane.jobs.add(piece);
    const watch = setInterval(() => {
        const now = performance.now();
        // While other pieces on the lane get bytes it is alive, and this one only waits for its turn.
        if (now - Math.max(last, lane.beat) > patience) {
            lane.pace = lane.since = lane.got = 0;
            cancel();
        } else if (now - last > Math.max(patience, 4 * quiet)) cancel();
        if (lane.since && now - lane.since > quiet / 5) measure(lane, now, quiet);
        // The better lane only has room after this one fell behind it, or when no pieces are left.
        // Nobody leaves before this one had time to show its speed.
        if (now - since > quiet / 5 && other?.pace > lane.pace && other.jobs.size < slots &&
            other.pace / (other.jobs.size + 1) > 2 * lane.pace / lane.jobs.size) {
            piece.moved = true;
            cancel();
        }
    }, quiet / 20);
    try {
        const response = await fetch(url, {
            signal: abort.signal,
            // A part of a file has no business in the browser's own cache.
            cache: have ? 'no-store' : piece.turn ? 'reload' : 'default',
            headers: have ? {Range: 'bytes=' + have + '-'} : {},
            credentials: lane.credentials,
        }).catch(lost);
        const {status, headers} = response;
        if (!response.ok) {
            // Behind a login only the lane with credentials gets anything.
            const barred = (status === 401 || status === 403) && lane.credentials === 'omit';
            if (barred && lanes.length > 1) lanes.pop();
            if (status === 416) piece.at = 0;
            throw Object.assign(Error('HTTP ' + status), {status,
                permanent: !barred && [401, 403, 404, 410].includes(status),
                line: barred || status >= 500 || status === 408 || status === 429});
        }
        const size = headers.get('Content-Encoding') ? 0 : Number(headers.get('Content-Length'));
        if (status === 206) {
            if (headers.get('Content-Range') !== `bytes ${have}-${length - 1}/${length}`) {
                piece.at = 0;
                wrong();
            }
        } else if (size && size !== length) wrong();
        // Without support for Range the whole file comes again. Skip what is already here.
        let at = status === 206 ? have : 0;
        const stream = response.body.getReader();
        while (at <= length) {
            const {done, value} = await stream.read().catch(lost);
            if (done) break;
            last = lane.beat = performance.now();
            if (!fresh) since = last;
            fresh = true;
            lane.since ||= last;
            lane.got += value.byteLength;
            const end = at + value.byteLength;
            if (end > piece.at && end <= length) {
                data.set(value.subarray(piece.at - at), piece.at);
                piece.at = end;
                report(end, 'fetch');
            }
            at = end;
        }
        // Too long, or cleanly ended too early without ever naming its length: some other page,
        // such as the sign-in of a public network.
        if (at > length || (at < length && status !== 206 && !size)) {
            piece.at = have;
            wrong();
        }
        if (at < length) lost();
    } catch (error) {
        // The browser connects anew after an error. If that goes on, the other lane is better.
        if (error.line && !error.status && !abort.signal.aborted) lane.pace /= 2;
        throw error;
    } finally {
        lane.jobs.delete(piece);
        if (!lane.jobs.size && lane.got) measure(lane, last, quiet);
        clearInterval(watch);
        signal.removeEventListener('abort', cancel);
        cancel(); // Let go of a body nobody is going to read.
    }
}

function wait(ms, signal) {
    return new Promise((resolve, reject) => {
        const end = settle => () => {
            clearTimeout(timer);
            signal.removeEventListener('abort', stop);
            globalThis.removeEventListener?.('online', go);
            settle(signal.reason);
        };
        const go = end(resolve), stop = end(reject);
        const timer = setTimeout(go, ms);
        signal.addEventListener('abort', stop, {once: true});
        globalThis.addEventListener?.('online', go, {once: true});
    });
}

// Fills `data` and returns what `check` makes of it. Only a wrong answer uses up a try: a bad length,
// a failed check, an unexpected status. A silent, broken or overloaded line does not. Its requests
// get further apart while nothing arrives, unless `stop` says that waiting makes no sense.
export async function load(url, data, line, signal, {check, report = () => {}, stop}) {
    const piece = {data, at: 0, turn: 0, idle: 0, lane: null, moved: false};
    let bad = 0;
    for (;;) {
        signal.throwIfAborted();
        const before = piece.at, start = performance.now();
        piece.lane = choose(line, piece);
        piece.moved = false;
        try {
            if (piece.at < data.byteLength) await request(url, piece, line, signal, report);
            piece.at = 0;
            return await check(data);
        } catch (error) {
            signal.throwIfAborted();
            // With all bytes here only the end of the answer got lost. There is nothing to wait for.
            if (piece.moved || (error.line && piece.at === data.byteLength)) continue;
            piece.idle = piece.at > before ? 0 : piece.idle + 1;
            if (error.permanent || (error.line ? stop?.(piece.idle) : ++bad >= line.tries)) throw error;
        }
        report(piece.at, 'retry', ++piece.turn);
        const pause = piece.idle && Math.min(15000, line.backoff * 2 ** (piece.idle - 1)) - performance.now() + start;
        await wait(Math.max(line.backoff / 4, pause), signal);
    }
}
