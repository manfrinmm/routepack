import { useState } from 'react'
import type { FormEvent } from 'react'
import { QueryClient, QueryClientProvider, useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { z } from 'zod'
import { ApiError, api, csrfSchema, sessionSchema } from './api'
import type { Session } from './api'
import { Catalog } from './Catalog'
import { Orders } from './Orders'
import { Planning } from './Planning'
import { Administration } from './Administration'
import { Dashboard } from './Dashboard'
import { PasswordReset } from './PasswordReset'

const client = new QueryClient({ defaultOptions: { queries: { retry: false } } })
const labels = {
  products: 'Produtos', vehicles: 'Frota',
}
type CatalogSection = keyof typeof labels

function Login() {
  const cache = useQueryClient()
  const [resetToken, setResetToken] = useState(() => new URLSearchParams(location.search).get('reset_password_token'))
  const [recovering, setRecovering] = useState(false)
  const login = useMutation({
    mutationFn: async (form: FormData) => {
      const { csrf_token } = await api('/auth/csrf', csrfSchema)
      const organizationId = form.get('organization_id')
      return api('/auth/login', sessionSchema, {
        method: 'POST', csrf: csrf_token,
        body: { auth: { email: form.get('email'), password: form.get('password'), organization_id: organizationId || undefined } },
      })
    },
    onSuccess: (session) => cache.setQueryData(['session'], session),
  })

  function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    login.mutate(new FormData(event.currentTarget))
  }

  if (resetToken || recovering) return <PasswordReset token={resetToken} onClose={() => {
    window.history.replaceState(null, '', location.pathname)
    setResetToken(null)
    setRecovering(false)
  }} />

  return <section className="card login">
    <div className="brand-mark" aria-hidden="true">RP</div>
    <p className="eyebrow">Logística de entregas</p>
    <h1>Entrar no RoutePack</h1>
    <p className="muted">Acesse sua operação de pedidos, frota e rotas.</p>
    <form onSubmit={submit}>
      <label>E-mail <input type="email" name="email" autoComplete="username" required /></label>
      <label>Senha <input type="password" name="password" autoComplete="current-password" required /></label>
      <label>Empresa (para contas com mais de um vínculo) <input name="organization_id" type="number" min="1" /></label>
      <button disabled={login.isPending}>Entrar</button>
    </form>
    {login.error && <p role="alert">{login.error.message}</p>}
    <button className="secondary" onClick={() => setRecovering(true)}>Esqueci a senha</button>
  </section>
}

function Workspace({ session }: { session: Session }) {
  const cache = useQueryClient()
  const [section, setSection] = useState<CatalogSection | 'dashboard' | 'planning' | 'dispatch' | 'admin' | 'orders'>(session.role === 'dispatch' ? 'dispatch' : 'dashboard')
  const logout = useMutation({
    mutationFn: () => api('/auth/logout', z.void(), { method: 'DELETE', csrf: session.csrf_token }),
    onSuccess: () => {
      cache.removeQueries({ predicate: (query) => query.queryKey[0] !== 'session' })
      cache.setQueryData(['session'], null)
    },
  })

  return <div className="workspace">
    <header className="workspace-header">
      <div className="brand"><div className="brand-mark" aria-hidden="true">RP</div>
        <div><strong>RoutePack</strong><span>{session.organization.name}</span></div></div>
      <button className="secondary" onClick={() => logout.mutate()} disabled={logout.isPending}>Sair</button>
    </header>
    <nav className="workspace-nav" aria-label="Módulos">
      {session.role !== 'dispatch' && <button aria-pressed={section === 'dashboard'} onClick={() => setSection('dashboard')}>Indicadores</button>}
      <button aria-pressed={section === 'orders'} onClick={() => setSection('orders')}>Pedidos</button>
      {session.role !== 'dispatch' && <button aria-pressed={section === 'planning'} onClick={() => setSection('planning')}>Planejamentos</button>}
      {session.role === 'dispatch' && <button aria-pressed={section === 'dispatch'} onClick={() => setSection('dispatch')}>Romaneio</button>}
      {(Object.keys(labels) as CatalogSection[]).map((key) =>
        <button key={key} aria-pressed={section === key} onClick={() => setSection(key)}>{labels[key]}</button>)}
      {session.role === 'administrator' && <button aria-pressed={section === 'admin'} onClick={() => setSection('admin')}>Administração</button>}
    </nav>
    <div className="workspace-content">
      {logout.error && <p role="alert">{logout.error.message}</p>}
      {section === 'planning' || section === 'dispatch'
      ? <Planning session={session} key={section} />
      : section === 'admin' ? <Administration session={session} />
        : section === 'dashboard' ? <Dashboard />
          : section === 'orders' ? <Orders session={session} />
            : <Catalog section={section} session={session} title={labels[section]} key={section} />}
    </div>
  </div>
}

function Entry() {
  const session = useQuery({
    queryKey: ['session'],
    queryFn: async () => {
      try {
        return await api('/auth/me', sessionSchema)
      } catch (error) {
        if (error instanceof ApiError && error.status === 401) return null
        throw error
      }
    },
    staleTime: Infinity,
  })
  if (session.isPending) return <p role="status">Conectando ao RoutePack…</p>
  if (session.error) return <section className="card"><p role="alert">{session.error.message}</p>
    <button onClick={() => void session.refetch()}>Tentar novamente</button></section>
  return session.data ? <Workspace session={session.data} /> : <Login />
}

export default function App() {
  return <QueryClientProvider client={client}><main><Entry /></main></QueryClientProvider>
}
