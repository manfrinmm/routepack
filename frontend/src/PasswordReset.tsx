import type { FormEvent } from 'react'
import { useMutation } from '@tanstack/react-query'
import { z } from 'zod'
import { api, csrfSchema } from './api'

export function PasswordReset({ token, onClose }: { token: string | null; onClose: () => void }) {
  const reset = useMutation({
    mutationFn: async (form: FormData) => {
      const { csrf_token } = await api('/auth/csrf', csrfSchema)
      const fields = Object.fromEntries(form)
      return api('/auth/password', z.void(), {
        csrf: csrf_token, method: token ? 'PATCH' : 'POST',
        body: token ? { password_reset: { ...fields, reset_password_token: token } } : fields,
      })
    },
  })

  function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    reset.mutate(new FormData(event.currentTarget))
  }

  return <section className="login card">
    <h1>{token ? 'Redefinir senha' : 'Recuperar senha'}</h1>
    {reset.isSuccess ? <p role="status">{token ? 'Senha atualizada. Entre com a nova senha.' : 'Se houver uma conta, você receberá as instruções por e-mail.'}</p> :
      <form onSubmit={submit}>
        {token ? <>
          <label>Nova senha <input name="password" type="password" minLength={12} required autoComplete="new-password" /></label>
          <label>Confirmar senha <input name="password_confirmation" type="password" minLength={12} required autoComplete="new-password" /></label>
        </> : <label>E-mail <input name="email" type="email" required autoComplete="email" /></label>}
        <button disabled={reset.isPending}>{token ? 'Redefinir senha' : 'Enviar instruções'}</button>
      </form>}
    {reset.error && <p role="alert">{reset.error.message}</p>}
    <button className="secondary" onClick={onClose}>Voltar ao login</button>
  </section>
}
