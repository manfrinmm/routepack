import { useState } from 'react'
import type { FormEvent } from 'react'
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { z } from 'zod'
import { api } from './api'
import type { Session } from './api'
import { AddressFields } from './AddressFields'
import { addressFromForm, addressSchema } from './address'

const company = z.object({ name: z.string(), document: z.string().nullable(), depot_address: addressSchema.nullable(),
  geocoding_error: z.string().optional() })
const roles = { administrator: 'Administrador', planner: 'Planejador', coordinator: 'Coordenador', dispatch: 'Expedição' }
const person = z.object({ id: z.number(), name: z.string(), email: z.string(), role: z.enum(['administrator', 'planner', 'coordinator', 'dispatch']) })
const connector = z.object({ id: z.number(), provider: z.string(), active: z.boolean(), last_received_at: z.string().nullable() })

export function Administration({ session }: { session: Session }) {
  const cache = useQueryClient()
  const [token, setToken] = useState('')
  const [notice, setNotice] = useState('')
  const [depotFormVersion, setDepotFormVersion] = useState(0)
  const org = useQuery({ queryKey: ['organization'], queryFn: () => api('/organization', company),
    refetchInterval: (query) => query.state.data?.depot_address?.geocoding_status === 'pending' ? 5_000 : false })
  const users = useQuery({ queryKey: ['admin-users'], queryFn: () => api('/users', z.array(person)) })
  const integrations = useQuery({ queryKey: ['admin-integrations'], queryFn: () => api('/integrations', z.array(connector)) })
  const write = useMutation({
    mutationFn: ({ path, method, body }: { path: string; method: string; body?: unknown }) =>
      api(path, z.unknown(), { method, csrf: session.csrf_token, body }),
    onSuccess: async (data) => {
      const issued = z.object({ webhook_token: z.string() }).safeParse(data)
      setToken(issued.success ? issued.data.webhook_token : '')
      await Promise.all(['admin-users', 'admin-integrations'].map((key) => cache.invalidateQueries({ queryKey: [key] })))
    },
  })
  const saveCompany = useMutation({
    mutationFn: (form: FormData) => {
      const depot = addressFromForm(form)
      return api('/organization', company, { method: 'PATCH', csrf: session.csrf_token, body: { organization: {
        name: form.get('name'), document: form.get('document'),
        depot_address: Object.values(depot).some(Boolean) ? depot : undefined,
      } } })
    },
    onSuccess: async (data) => {
      cache.setQueryData(['organization'], data)
      cache.setQueryData(['depot'], data.depot_address)
      cache.setQueryData<Session>(['session'], (current) => current && ({
        ...current, organization: { ...current.organization, name: data.name },
      }))
      setDepotFormVersion((current) => current + 1)
      setNotice(data.geocoding_error ?? 'Dados da empresa salvos.')
      await Promise.all(['organization', 'depot'].map((key) => cache.invalidateQueries({ queryKey: [key] })))
    },
  })

  function submit(path: string, method: string, key: string, event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    const form = event.currentTarget
    write.mutate({ path, method, body: { [key]: Object.fromEntries(new FormData(form)) } },
      { onSuccess: () => { if (method === 'POST') form.reset() } })
  }

  return <>
    <div className="page-heading"><div><p className="eyebrow">Configurações</p><h1>Administração</h1>
      <p className="muted">Gerencie a empresa, o depósito e o acesso à operação.</p></div></div>
    <section className="card">
      <h2>Dados da empresa</h2>
      {org.isPending && <p role="status">Carregando dados da empresa…</p>}
      {org.data && <form onSubmit={(event) => { event.preventDefault(); setNotice(''); saveCompany.mutate(new FormData(event.currentTarget)) }}>
        <div className="fields"><label>Empresa <input name="name" defaultValue={org.data.name} required /></label>
          <label>Documento <input name="document" defaultValue={org.data.document ?? ''} /></label></div>
        <p className="muted">As novas rotas saem do depósito e retornam a ele. A otimização exige coordenadas confirmadas.</p>
        <AddressFields key={depotFormVersion} legend="Endereço do depósito" address={org.data.depot_address ?? undefined}
          csrf={session.csrf_token} optional={!org.data.depot_address} />
        <button disabled={saveCompany.isPending}>{saveCompany.isPending ? 'Salvando…' : 'Salvar empresa'}</button>
        {notice && <p className="notice" role="status">{notice}</p>}
        {saveCompany.error && <p role="alert">{saveCompany.error.message}</p>}
      </form>}
    </section>
    <section className="card">
      <h2>Usuários</h2>
      <ul className="record-list">{users.data?.map((row) => <li key={row.id}>
        <div><strong>{row.name}</strong><p className="muted">{row.email} · {roles[row.role]}</p></div>
        <div className="actions">
        <select aria-label={`Papel de ${row.name}`} value={row.role} disabled={write.isPending} onChange={(event) =>
          write.mutate({ path: `/users/${row.id}`, method: 'PATCH', body: { user: { role: event.target.value } } })}>
          {Object.entries(roles).map(([role, name]) => <option value={role} key={role}>{name}</option>)}
        </select>
        <button className="secondary" disabled={write.isPending} onClick={() =>
          write.mutate({ path: `/users/${row.id}`, method: 'DELETE' })}>Desativar vínculo</button>
        </div>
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
      <ul className="record-list">{integrations.data?.map((row) => <li key={row.id}>
        <div><strong>{row.provider}</strong><p className="muted">{row.active ? 'Ativa' : 'Inativa'} · {row.last_received_at ? `Último recebimento: ${row.last_received_at}` : 'Nenhum pedido recebido'}</p></div>
        <div className="actions">
        <button className="secondary" disabled={write.isPending} onClick={() => write.mutate({
          path: `/integrations/${row.id}`, method: 'PATCH', body: { integration: { active: !row.active } },
        })}>{row.active ? 'Desativar' : 'Ativar'}</button>
        <button className="secondary" disabled={write.isPending} onClick={() => write.mutate({
          path: `/integrations/${row.id}`, method: 'PATCH', body: { integration: { rotate_token: true } },
        })}>Substituir token</button>
        </div>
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
