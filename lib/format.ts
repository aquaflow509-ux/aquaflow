export const money = (v: any, currency = 'GHS') =>
  new Intl.NumberFormat('en-GH', { style: 'currency', currency }).format(Number(v || 0));
export const get = (row: any, path: string) => path.split('.').reduce((o, k) => o?.[k], row);
export const title = (k: string) => k.replace(/_/g, ' ').replace(/^./, c => c.toUpperCase());
export const today = () => new Date().toISOString().slice(0, 10); // Ghana is UTC+0
