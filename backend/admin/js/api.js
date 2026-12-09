// API client and admin session.
const BASE = new URL('../api', document.baseURI).pathname.replace(/\/$/, '');
const KEY = 'rd_admin_token';

export const session = {
  get token() { return sessionStorage.getItem(KEY); },
  set(token) { sessionStorage.setItem(KEY, token); },
  clear() { sessionStorage.removeItem(KEY); },
  onExpired: () => {},
};

export class ApiError extends Error {
  constructor(message, status) { super(message); this.status = status; }
}

/** Calls /backend/api{path}. Returns `data`, throws ApiError with the server's message. */
export async function api(path, { method = 'GET', body, query } = {}) {
  let url = BASE + path;
  if (query) {
    const qs = new URLSearchParams(Object.entries(query).filter(([, v]) => v !== undefined && v !== null && v !== ''));
    if ([...qs].length) url += (url.includes('?') ? '&' : '?') + qs;
  }
  const headers = { 'Content-Type': 'application/json' };
  if (session.token) headers.Authorization = 'Bearer ' + session.token;

  let res;
  try {
    res = await fetch(url, { method, headers, body: body ? JSON.stringify(body) : undefined });
  } catch (_) {
    throw new ApiError('Network error. Check your connection.', 0);
  }
  let json = null;
  try { json = await res.json(); } catch (_) {}
  if (res.status === 401 && !path.startsWith('/admin/login')) {
    session.clear();
    session.onExpired();
    throw new ApiError('Session expired. Sign in again.', 401);
  }
  if (!res.ok || !json || json.success === false) {
    throw new ApiError((json && json.error) || `Request failed (HTTP ${res.status})`, res.status);
  }
  return json.data;
}

/** Shorthand for the generic paginated lists. */
export const list = (type, query = {}) => api('/admin/list', { query: { type, ...query } });
