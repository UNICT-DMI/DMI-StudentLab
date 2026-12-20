import type {
  VercelRequest,
  VercelResponse,
} from '@vercel/node';

/*
 * Caricamento dei file degli utenti (gruppi, personale, condivisioni, docenti,
 * proposte, allegati delle domande).
 *
 * Prima qui si firmava un indirizzo di Vercel Blob. Ora i file vanno su Google
 * Drive: questa funzione inoltra la richiesta al backend (/uploads/session), che
 * fa le stesse verifiche di prima e apre su Drive una sessione di caricamento.
 * La risposta ha la stessa forma (presigned_url), quindi anche le versioni
 * dell'app già installate caricano su Drive con lo stesso PUT di prima.
 */

const ALLOWED_ORIGINS = new Set([
  'https://studentlab.net',
  'https://www.studentlab.net',
  'https://studentlab-487da.web.app',
  'https://studentlab-487da.firebaseapp.com',
  'http://localhost:3000',
  'http://localhost:5000',
  'http://localhost:8080',
]);

function backendUrl(): string | null {
  const value =
    process.env.STUDENTLAB_API_URL ??
    process.env.FASTAPI_BASE_URL ??
    process.env.API_BASE_URL;
  return value ? value.trim().replace(/\/+$/, '') : null;
}

export default async function handler(
  request: VercelRequest,
  response: VercelResponse,
) {
  const origin = typeof request.headers.origin === 'string' ? request.headers.origin : '';
  if (origin && ALLOWED_ORIGINS.has(origin)) {
    response.setHeader('Access-Control-Allow-Origin', origin);
  }
  response.setHeader('Vary', 'Origin');
  response.setHeader('Access-Control-Allow-Methods', 'POST, OPTIONS');
  response.setHeader('Access-Control-Allow-Headers', 'Authorization, Content-Type, Accept');
  response.setHeader('Access-Control-Max-Age', '86400');

  if (request.method === 'OPTIONS') {
    if (origin && !ALLOWED_ORIGINS.has(origin)) {
      return response.status(403).json({ error: 'Origine non autorizzata.' });
    }
    return response.status(204).end();
  }
  if (request.method !== 'POST') {
    response.setHeader('Allow', 'POST, OPTIONS');
    return response.status(405).json({ error: 'Metodo non consentito.' });
  }

  const backend = backendUrl();
  if (!backend) {
    return response.status(500).json({ error: 'Backend non configurato.' });
  }
  const authorization = request.headers.authorization;
  if (typeof authorization !== 'string' || !authorization.toLowerCase().startsWith('bearer ')) {
    return response.status(401).json({ error: 'Autenticazione richiesta.' });
  }

  let body: Record<string, unknown>;
  try {
    const parsed = typeof request.body === 'string' ? JSON.parse(request.body) : request.body;
    if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
      return response.status(400).json({ error: 'Richiesta non valida.' });
    }
    body = parsed as Record<string, unknown>;
  } catch {
    return response.status(400).json({ error: 'Richiesta non valida.' });
  }

  try {
    const forwarded = await fetch(`${backend}/uploads/session`, {
      method: 'POST',
      headers: { Authorization: authorization.trim(), 'Content-Type': 'application/json' },
      // L'origine del browser serve a Google per accettare il caricamento dal sito.
      body: JSON.stringify({ ...body, origin: ALLOWED_ORIGINS.has(origin) ? origin : null }),
    });
    let data: Record<string, unknown> = {};
    try {
      const parsed = await forwarded.json();
      if (parsed && typeof parsed === 'object' && !Array.isArray(parsed)) {
        data = parsed as Record<string, unknown>;
      }
    } catch {
      data = {};
    }
    if (!forwarded.ok) {
      const detail = typeof data.detail === 'string' ? data.detail : 'Caricamento non autorizzato.';
      return response.status(forwarded.status >= 400 && forwarded.status < 600 ? forwarded.status : 502)
        .json({ error: detail, detail });
    }
    return response.status(200).json(data);
  } catch {
    return response.status(502).json({ error: 'Non è stato possibile preparare un caricamento sicuro.' });
  }
}
