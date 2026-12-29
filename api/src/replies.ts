export function reply(status: number, body: unknown, headers: Record<string, string> = {}): Response {
  return Response.json(body, { status, headers: { 'cache-control': 'no-store', ...headers } });
}

export const unauthorized = () => reply(401, { error: 'unauthorized' });

export const notFound = () => reply(404, { error: 'not_found' });
