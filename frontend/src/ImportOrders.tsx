import { useState } from 'react'
import type { FormEvent } from 'react'
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { z } from 'zod'
import { api } from './api'

const batch = z.object({
  id: z.number(), filename: z.string(), status: z.enum(['processing', 'complete', 'partial', 'failed']),
  diagnostics: z.array(z.object({ order_number: z.string().optional(), message: z.string() })),
})
const statuses = { processing: 'Processando', complete: 'Concluída', partial: 'Parcial', failed: 'Falhou' }

export function ImportOrders({ csrf }: { csrf: string }) {
  const cache = useQueryClient()
  const [id, setId] = useState<number>()
  const upload = useMutation({
    mutationFn: (body: FormData) => api('/orders/imports', batch, { method: 'POST', csrf, body }),
    onSuccess: (data) => setId(data.id),
  })
  const result = useQuery({ queryKey: ['import', id], enabled: id !== undefined,
    queryFn: async () => {
      const data = await api(`/imports/${id}`, batch)
      if (data.status !== 'processing') {
        await Promise.all(['orders', 'planning-orders', 'dashboard'].map((key) => cache.invalidateQueries({ queryKey: [key] })))
      }
      return data
    },
    refetchInterval: (query) => query.state.data?.status === 'processing' ? 2_000 : false,
  })

  function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    upload.mutate(new FormData(event.currentTarget))
  }

  return <section className="card">
    <h2>Importar pedidos</h2>
    <p className="muted">Use os IDs dos destinos e das embalagens já cadastrados. As quantidades em unidades devem corresponder a embalagens inteiras.</p>
    <form onSubmit={submit}>
      <label>Arquivo CSV ou XLSX <input type="file" accept=".csv,.xlsx" name="file" required /></label>
      <button disabled={upload.isPending}>Importar</button>
    </form>
    {result.data && <p role="status">{result.data.filename} · {statuses[result.data.status]}</p>}
    {result.data?.diagnostics.map((error, index) => <p role="alert" key={index}>{error.order_number && `${error.order_number}: `}{error.message}</p>)}
    {(upload.error || result.error) && <p role="alert">{(upload.error ?? result.error)?.message}</p>}
  </section>
}
