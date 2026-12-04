import { cleanLabel, issueAddress, accountPath } from './accounts.js';
import { deriveKey } from './wallet.js';

const states = ['open', 'cancelled', 'expired', 'archived'];
export const MAX_SATS = 2100000000000000;
export function satoshis(text) {
  if (!/^(0|[1-9][0-9]{0,15})$/.test(String(text))) throw new Error('Enter whole satoshis.');
  const n = Number(text);
  if (!Number.isSafeInteger(n) || n > MAX_SATS) throw new Error('Invalid bitcoin amount.');
  return n;
}
function exact(o, names) {
  if (!o || Array.isArray(o) || Object.keys(o).sort().join() !== [...names].sort().join()) throw new Error('Invalid workflow fields.');
}
export const newWorkflow = () => ({ project: true, invoices: [] });
export function validateWorkflow(w, account) {
  exact(w, ['project', 'invoices']);
  if (w.project !== true || !Array.isArray(w.invoices) || w.invoices.length > 100000) throw new Error('Invalid project.');
  const indices = new Set();
  const labels = new Map(account.recent.map(r => [r.index,r.label]));
  for (const i of w.invoices) {
    exact(i, ['index', 'label', 'amountSats', 'createdAt', 'state']);
    if (!Number.isInteger(i.index) || i.index < 0 || i.index >= account.nextAddressIndex || indices.has(i.index) ||
      typeof i.label !== 'string' || i.label !== cleanLabel(i.label) ||
      labels.get(i.index) !== i.label ||
      !Number.isSafeInteger(i.createdAt) || i.createdAt < 0 || !states.includes(i.state)) throw new Error('Invalid invoice.');
    if (i.amountSats !== null) { if (typeof i.amountSats !== 'number') throw new Error('Invalid invoice amount.'); satoshis(i.amountSats); }
    indices.add(i.index);
  }
  return w;
}
export function createInvoice(wallet, testnet, account, label, amount, createdAt = Date.now()) {
  const issued = issueAddress(wallet, testnet, account, label);
  const invoice = { index: account.nextAddressIndex, label: cleanLabel(label), amountSats: amount === '' ? null : satoshis(amount), createdAt, state: 'open' };
  issued.account.workflow = { project: true, invoices: [...(account.workflow?.invoices || []), invoice] };
  validateWorkflow(issued.account.workflow, issued.account);
  return { ...issued, invoice };
}
export function invoiceURI(address, invoice) {
  if (invoice.amountSats === null) return `bitcoin:${address}`;
  const sats = BigInt(invoice.amountSats);
  return `bitcoin:${address}?amount=${sats / 100000000n}.${String(sats % 100000000n).padStart(8, '0')}`;
}
export function exportLabels(wallet, testnet, account) {
  return account.recent.map(r => JSON.stringify({ type: 'addr', ref: deriveKey(wallet, `${accountPath(account.index, testnet)}/0/${r.index}`, testnet).native, label: r.label })).join('\n');
}
export function preservesWorkflow(old, next) {
  return !old || !!next && old.invoices.every(i => next.invoices.some(n => n.index === i.index && n.label === i.label && n.amountSats === i.amountSats && n.createdAt === i.createdAt));
}
export function mergeWorkflow(a, b) {
  if (!a) return structuredClone(b);
  if (!b) return structuredClone(a);
  const invoices = new Map(a.invoices.map(i => [i.index, i]));
  for (const i of b.invoices) {
    if (invoices.has(i.index) && !['index','label','amountSats','createdAt','state'].every(k => invoices.get(i.index)[k] === i[k])) throw new Error('Conflicting invoice.');
    invoices.set(i.index, i);
  }
  return { project: true, invoices: [...invoices.values()].sort((a, b) => a.index - b.index) };
}
