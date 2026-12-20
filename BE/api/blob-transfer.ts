import type { VercelRequest, VercelResponse } from '@vercel/node';
// Il file d'appoggio dei trasferimenti verso Drive/MEGA ora va su Google Drive (cartella dei caricamenti › Trasferimenti).
// Questa funzione inoltra al backend Python (/uploads/transfer-session), che fa la stessa verifica di prima
// e apre la sessione di caricamento su Drive. La risposta resta { upload_url }.
export default async function handler(req: VercelRequest, res: VercelResponse) {
  const origins = (process.env.STUDENTLAB_WEB_ORIGINS || 'https://studentlab.net,https://www.studentlab.net,https://studentlab-487da.web.app,https://studentlab-487da.firebaseapp.com').split(',');
  const origin = String(req.headers.origin || '');
  if (origins.includes(origin)) res.setHeader('Access-Control-Allow-Origin', origin);
  res.setHeader('Vary', 'Origin'); res.setHeader('Access-Control-Allow-Headers', 'Authorization,Content-Type');
  res.setHeader('Access-Control-Allow-Methods', 'POST,OPTIONS'); res.setHeader('Cache-Control', 'no-store');
  if (req.method === 'OPTIONS') return res.status(204).end();
  if (req.method !== 'POST') return res.status(405).json({ detail: 'Metodo non disponibile.' });
  const authorization = req.headers.authorization;
  const id = req.body?.job_id;
  const scope = req.body?.scope === 'student' ? 'student' : 'admin';
  if (!authorization?.startsWith('Bearer ') || !/^[a-f0-9-]{36}$/.test(id || '')) return res.status(403).json({ detail: 'Caricamento non autorizzato.' });
  const base = (process.env.STUDENTLAB_API_URL || process.env.FASTAPI_BASE_URL || process.env.API_BASE_URL || 'https://dmi-student-lab.vercel.app').replace(/\/+$/, '');
  try {
    const r = await fetch(`${base}/uploads/transfer-session`, {
      method: 'POST',
      headers: { Authorization: authorization, 'Content-Type': 'application/json' },
      body: JSON.stringify({ job_id: id, scope, origin: origins.includes(origin) ? origin : null }),
      signal: AbortSignal.timeout(40000),
    });
    const data = await r.json().catch(() => ({}));
    if (!r.ok) return res.status(r.status).json({ detail: data?.detail || 'Caricamento non autorizzato o scaduto.' });
    if (typeof data?.upload_url !== 'string' || !data.upload_url.startsWith('https://')) throw Error();
    return res.status(200).json({ upload_url: data.upload_url });
  } catch { return res.status(503).json({ detail: 'Caricamento temporaneamente non disponibile.' }); }
}
