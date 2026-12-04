import { parseDescriptorPair } from './descriptors.js';
import { endpointURL } from './chain-reader.js';
import { satoshis } from './workflows.js';
export function parseWatch(raw, testnet) {
  if (typeof raw !== 'string' || new TextEncoder().encode(raw).length > 10000) throw new Error('Watch metadata too large.');
  const c = JSON.parse(raw);
  const fields=['format','version','network','receive','change','through','budget','endpoint','archived','archiveReason'];
  if (c?.version === 2) fields.push('lookahead');
  if (!c || Object.keys(c).sort().join() !== fields.sort().join() || c.format !== 'walletmanager-watch' || ![1,2].includes(c.version) || c.network !== (testnet?'testnet':'mainnet') ||
    !Array.isArray(c.through) || c.through.length !== 2 || c.through.some(n => !Number.isInteger(n) || n < 0 || n > 1979) || typeof c.archived !== 'boolean' ||
    typeof c.endpoint !== 'string' || typeof c.archiveReason !== 'string' || Array.from(c.archiveReason).length > 200 || c.archived && !c.archiveReason.trim()) throw new Error('Invalid watch metadata.');
  parseDescriptorPair(c.receive,c.change,testnet);
  if(c.budget!==null){if(typeof c.budget!=='string')throw new Error('Invalid budget.');satoshis(c.budget);}
  if(c.endpoint)endpointURL(c.endpoint);
  if (c.version === 1) { c.version = 2; c.lookahead = 20; }
  if (!Number.isInteger(c.lookahead) || c.lookahead < 1 || c.lookahead > 100) throw new Error("Invalid lookahead.");
  return c;
}
