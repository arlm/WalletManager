import { MAX_SATS } from './workflows.js';
export const genesis = ['000000000019d6689c085ae165831e934ff763ae46a2a6c172b3f1b60a8ce26f', '000000000933ea01ad0ee984209779baaec3ced90fa3f408719526f8d77f4943'];
const whole = value => { if (!Number.isSafeInteger(value) || value < 0) throw new Error('Invalid chain response.'); return value; };
export function chainStats(data, address) {
  if (data.address !== address) throw new Error('Address mismatch from server.');
  for (const stats of [data.chain_stats, data.mempool_stats]) for (const field of ['funded_txo_sum','spent_txo_sum','tx_count']) whole(stats?.[field]);
  const confirmed = data.chain_stats.funded_txo_sum - data.chain_stats.spent_txo_sum;
  const unconfirmed = data.mempool_stats.funded_txo_sum - data.mempool_stats.spent_txo_sum;
  if (confirmed < 0 || confirmed > MAX_SATS || !Number.isSafeInteger(confirmed + unconfirmed) || confirmed + unconfirmed < 0 || confirmed + unconfirmed > MAX_SATS || Math.abs(unconfirmed) > MAX_SATS) throw new Error('Invalid chain balance.');
  return { address, confirmed, unconfirmed, received: data.chain_stats.funded_txo_sum, pendingReceived: data.mempool_stats.funded_txo_sum, pending: data.mempool_stats.tx_count > 0, used: data.chain_stats.tx_count + data.mempool_stats.tx_count > 0 };
}
export function endpointURL(text) {
  const url = new URL(text);
  if (url.protocol !== 'https:' || url.username || url.password || url.search || url.hash) throw new Error('Use an HTTPS Esplora endpoint without credentials or query.');
  return url.href.replace(/\/$/, '');
}
export async function scanAccount(pair, endpoint, through, request = fetch, signal = undefined, lookahead = 20) {
  endpoint = endpointURL(endpoint);
  if (!Number.isInteger(lookahead) || lookahead < 1 || lookahead > 100) throw new Error("Use a lookahead from 1 to 100.");
  if (through.length !== 2 || through.some(n => !Number.isInteger(n) || n < 0 || n > 1979)) throw new Error('Scan range must be from 0 to 1979.');
  const get = async (path, json = false) => {
    signal?.throwIfAborted();
    let response;
    for (let attempt = 0; attempt < 3; attempt++) {
      response = await request(`${endpoint}/${path}`, { signal: signal ? AbortSignal.any([signal, AbortSignal.timeout(15000)]) : AbortSignal.timeout(15000), redirect: 'error', cache: 'no-store', credentials: 'omit', referrerPolicy: 'no-referrer' });
      signal?.throwIfAborted();
      if (response.status !== 429 || attempt === 2) break;
      const retry = response.headers?.get?.('retry-after');
      const seconds = retry !== null && retry !== undefined && /^\d+$/.test(retry) ? Number(retry) : 30 * (attempt + 1);
      await response.body?.cancel?.();
      await new Promise((resolve, reject) => {
        const abort = () => { clearTimeout(timer); reject(signal.reason); };
        const timer = setTimeout(() => { signal?.removeEventListener('abort', abort); resolve(); }, Math.min(60, seconds) * 1000);
        signal?.addEventListener('abort', abort, { once: true });
        if (signal?.aborted) abort();
      });
    }
    if (!response.ok) throw new Error(`Chain service HTTP ${response.status ?? 'error'}. Balance is unknown.`);
    const raw = await response.text(); signal?.throwIfAborted(); if (raw.length > 100000) throw new Error('Chain response too large.');
    return json ? JSON.parse(raw) : raw.trim();
  };
  const testnet = pair[0].address(0).startsWith('tb1');
  if (await get('block-height/0') !== genesis[Number(testnet)]) throw new Error('Server belongs to a different network.');
  const tip = await get('blocks/tip/hash');
  const heightText = await get('blocks/tip/height');
  if (!/^(0|[1-9][0-9]*)$/.test(heightText)) throw new Error('Invalid chain height.');
  const height = Number(heightText); whole(height);
  if (!/^[0-9a-f]{64}$/.test(tip)) throw new Error('Invalid chain tip.');
  const rows = [];
  for (let branch = 0; branch < 2; branch++) {
    let gap = 0, index = 0;
    for (; index < 2000 && (index <= through[branch] || gap < lookahead); index++) {
      const address = pair[branch].address(index), row = chainStats(await get(`address/${address}`, true), address);
      rows.push({...row, branch, index}); gap = row.used ? 0 : gap + 1;
    }
    if (gap < lookahead || index <= through[branch]) throw new Error('Discovery limit reached. Balance is incomplete; extend discovery in a compatible wallet.');
  }
  if (await get('blocks/tip/hash') !== tip) throw new Error('Chain tip changed. Synchronize again.');
  const received = rows.filter(r=>r.branch===0).reduce((n,r)=>n+r.received,0);
  if (!Number.isSafeInteger(received)) throw new Error('Invalid aggregate receipts.');
  const confirmed = rows.reduce((n,r) => n+r.confirmed, 0), unconfirmed = rows.reduce((n,r) => n+r.unconfirmed, 0);
  if (![confirmed,unconfirmed].every(Number.isSafeInteger) || confirmed > MAX_SATS) throw new Error('Invalid aggregate balance.');
  return {endpoint, height, tip, checkedAt: Date.now(), confirmed, unconfirmed, pending: rows.some(r => r.pending), rows, complete: true};
}
export function paymentStatus(row, expected) {
  if (!row) return 'unknown';
  if (row.pendingReceived > 0) return 'unconfirmed';
  if (!row.received) return 'not observed';
  if (expected === null || row.received === expected) return 'confirmed';
  return row.received < expected ? 'partial' : 'excess';
}
export function canClose(snapshot, openInvoices, now = Date.now()) {
  return !!snapshot && snapshot.complete === true && now >= snapshot.checkedAt && now - snapshot.checkedAt < 60000 && snapshot.confirmed === 0 && snapshot.unconfirmed === 0 && !snapshot.pending && openInvoices === 0;
}
