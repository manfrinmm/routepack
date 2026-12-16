import { z } from 'zod'

const errorSchema = z.object({ error: z.string(), details: z.record(z.string(), z.array(z.string())).optional() })
export const csrfSchema = z.object({ csrf_token: z.string() })
export const sessionSchema = csrfSchema.extend({
  user: z.object({ id: z.number(), name: z.string() }),
  organization: z.object({ id: z.number(), name: z.string() }),
  role: z.enum(['administrator', 'planner', 'coordinator', 'dispatch']),
})
export type Session = z.infer<typeof sessionSchema>

export class ApiError extends Error {
  readonly status: number

  constructor(message: string, status: number) {
    super(message)
    this.status = status
  }
}

export async function api<T>(path: string, schema: z.ZodType<T>, options: {
  method?: string
  body?: unknown
  csrf?: string
} = {}): Promise<T> {
  const { method = 'GET', body, csrf } = options
  const headers = new Headers({ Accept: 'application/json' })
  if (csrf) headers.set('X-CSRF-Token', csrf)
  if (body !== undefined && !(body instanceof FormData)) headers.set('Content-Type', 'application/json')
  const response = await fetch(`/api/v1${path}`, {
    method, headers, body: body instanceof FormData ? body : body === undefined ? undefined : JSON.stringify(body),
  })
  const data: unknown = response.status === 204 ? undefined : await response.json().catch(() => undefined)
  if (!response.ok) {
    const error = errorSchema.safeParse(data)
    if (!error.success) throw new ApiError(`Falha na API (${response.status}).`, response.status)
    const details = Object.values(error.data.details ?? {}).flat().join(' ')
    throw new ApiError(`${error.data.error}${details ? ` ${details}` : ''}`, response.status)
  }
  const parsed = schema.safeParse(data)
  if (!parsed.success) throw new ApiError('A API retornou um formato inesperado.', response.status)
  return parsed.data
}
