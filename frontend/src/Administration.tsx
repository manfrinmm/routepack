import { useState } from 'react'
import type { FormEvent } from 'react'
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { z } from 'zod'
import { api } from './api'
import type { Session } from './api'

const company = z.object({ name: z.string(), document: z.string().nullable() })
const roles = { administrator: 'Administrador', planner: 'Planejador', coordinator: 'Coordenador', dispatch: 'Expedição' }
const person = z.object({ id: z.number(), name: z.string(), email: z.string(), role: z.enum(['administrator', 'planner', 'coordinator', 'dispatch']) })
const connector = z.object({ id: z.number(), provider: z.string(), active: z.boolean(), last_received_at: z.string().nullable() })

export function Administration({ session }: { session: Session }) {
  const cache = useQueryClient()
  const [token, setToken] = useState('')
  const org = useQuery({ queryKey: ['admin-org'], queryFn: () => api('/organization', company) })
  const users = useQuery({ queryKey: ['admin-users'], queryFn: () => api('/users', z.array(person)) })
  const integrations = useQuery({ queryKey: ['admin-integrations'], queryFn: () => api('/integrations', z.array(connector)) })
  const write = useMutation({
    mutationFn: ({ path, method, body }: { path: string; method: string; body?: unknown }) =>
      api(path, z.unknown(), { method, csrf: session.csrf_token, body }),
    onSuccess: async (data) => {
      const issued = z.object({ webhook_token: z.string() }).safeParse(data)
      setToken(issued.success ? issued.data.webhook_token : '')
      await Promise.all(['admin-org', 'admin-users', 'admin-integrations'].map((key) => cache.invalidateQueries({ queryKey: [key] })))
    },
  })

  function submit(path: string, method: string, key: string, event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    const form = event.currentTarget
    write.mutate({ path, method, body: { [key]: Object.fromEntries(new FormData(form)) } },
      { onSuccess: () => { if (method === 'POST') form.reset() } })
  }

  return <>
    <section className="card">
      <h1>Administração</h1>
      {org.data && <form onSubmit={(event) => submit('/organization', 'PATCH', 'organization', event)}>
        <div className="fields"><label>Empresa <input name="name" defaultValue={org.data.name} required /></label>
          <label>Documento <input name="document" defaultValue={org.data.document ?? ''} /></label></div>
        <button disabled={write.isPending}>Salvar empresa</button>
      </form>}
    </section>
    <section className="card">
      <h2>Usuários</h2>
      <ul>{users.data?.map((row) => <li className="actions" key={row.id}>
        {row.name} · {row.email} · {roles[row.role]}
        <select aria-label={`Papel de ${row.name}`} value={row.role} disabled={write.isPending} onChange={(event) =>
          write.mutate({ path: `/users/${row.id}`, method: 'PATCH', body: { user: { role: event.target.value } } })}>
          {Object.entries(roles).map(([role, name]) => <option value={role} key={role}>{name}</option>)}
        </select>
        <button className="secondary" disabled={write.isPending} onClick={() =>
          write.mutate({ path: `/users/${row.id}`, method: 'DELETE' })}>Desativar vínculo</button>
      </li>)}</ul>
      <form onSubmit={(event) => submit('/users', 'POST', 'user', event)}><div className="fields">
        <label>Nome <input name="name" required /></label><label>E-mail <input name="email" type="email" required /></label>
        <label>Senha inicial (deixe em branco para conta existente) <input name="password" type="password" autoComplete="new-password" minLength={12} /></label>
        <label>Papel <select name="role" defaultValue="planner">
          {Object.entries(roles).map(([role, name]) => <option value={role} key={role}>{name}</option>)}
        </select></label>
      </div><button disabled={write.isPending}>Adicionar vínculo</button></form>
    </section>
    <section className="card">
      <h2>Integrações de pedidos</h2>
      <ul>{integrations.data?.map((row) => <li className="actions" key={row.id}>
        {row.provider} · {row.active ? 'Ativa' : 'Inativa'} · {row.last_received_at ? `Último recebimento: ${row.last_received_at}` : 'Nenhum pedido recebido'}
        <button className="secondary" disabled={write.isPending} onClick={() => write.mutate({
          path: `/integrations/${row.id}`, method: 'PATCH', body: { integration: { active: !row.active } },
        })}>{row.active ? 'Desativar' : 'Ativar'}</button>
        <button className="secondary" disabled={write.isPending} onClick={() => write.mutate({
          path: `/integrations/${row.id}`, method: 'PATCH', body: { integration: { rotate_token: true } },
        })}>Substituir token</button>
      </li>)}</ul>
      <form onSubmit={(event) => submit('/integrations', 'POST', 'integration', event)}>
        <label>Nome do provedor <input name="provider" required /></label>
        <button disabled={write.isPending}>Criar integração</button>
      </form>
      {token && <label>Copie agora: o token não será exibido novamente.<input readOnly value={token} /></label>}
    </section>
    {[org.error, users.error, integrations.error, write.error].map((error, index) =>
      error && <p role="alert" key={index}>{error.message}</p>)}
  </>
}
