import { useState } from 'react'
import type { FormEvent } from 'react'
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { z } from 'zod'
import { api } from './api'
import type { Session } from './api'

const rowSchema = z.object({ id: z.number() }).catchall(z.unknown())
const rowsSchema = z.array(rowSchema)
const fields = {
  products: [['name', 'Nome'], ['sku', 'SKU']],
  vehicles: [['plate', 'Placa'], ['type', 'Tipo'], ['max_payload_kg', 'Capacidade (kg)'], ['internal_length_m', 'Comprimento interno (m)'], ['internal_width_m', 'Largura interna (m)'], ['internal_height_m', 'Altura interna (m)'], ['cost_per_km', 'Custo por km (R$)']],
  packages: [['name', 'Nome da embalagem'], ['units_per_package', 'Unidades por embalagem'], ['weight_kg', 'Peso (kg)'], ['length_m', 'Comprimento (m)'], ['width_m', 'Largura (m)'], ['height_m', 'Altura (m)']],
} as const
const names = { products: 'product', vehicles: 'vehicle' } as const
type Section = keyof typeof names
type Row = z.infer<typeof rowSchema>

const label = (row: Row) => String(row.name ?? row.plate)
const numeric = (name: string) => /(?:_m|_kg|_km|_package)$/.test(name)

export function Catalog({ section, title, session }: { section: Section; title: string; session: Session }) {
  const cache = useQueryClient()
  const [selected, setSelected] = useState<Row>()
  const mayWrite = session.role === 'administrator' || (section === 'vehicles' ? session.role === 'coordinator' : session.role === 'planner')
  const rows = useQuery({ queryKey: ['catalog', section], queryFn: () => api(`/${section}`, rowsSchema) })
  const productPackages = useQuery({ queryKey: ['packages', selected?.id], queryFn: () => api(`/products/${selected?.id}/packages`, rowsSchema),
    enabled: section === 'products' && selected !== undefined })
  const write = useMutation({
    mutationFn: ({ path, method, body }: { path: string; method: string; body?: unknown }) =>
      api(path, z.unknown(), { method, csrf: session.csrf_token, body }),
    onSuccess: async () => {
      await Promise.all(['catalog', 'packages', 'order-products', 'planning-vehicles'].map((key) => cache.invalidateQueries({ queryKey: [key] })))
    },
  })

  function save(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    const element = event.currentTarget
    const form = new FormData(element)
    const attributes: Record<string, unknown> = Object.fromEntries(form)
    if (section === 'vehicles') attributes.active = form.has('active')
    write.mutate({
      path: selected ? `/${section}/${selected.id}` : `/${section}`, method: selected ? 'PATCH' : 'POST',
      body: { [names[section]]: attributes },
    }, { onSuccess: () => { setSelected(undefined); element.reset() } })
  }

  function savePackage(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    const form = event.currentTarget
    write.mutate({ path: `/products/${selected?.id}/packages`, method: 'POST', body: { product_package: Object.fromEntries(new FormData(form)) } },
      { onSuccess: () => form.reset() })
  }

  return <>
    <div className="page-heading"><div><p className="eyebrow">Cadastros</p><h1>{title}</h1>
      <p className="muted">{section === 'products' ? 'Organize o catálogo e as embalagens de cada produto.' : 'Gerencie capacidade, dimensões e custo da frota.'}</p>
    </div></div>
    <section className="card">
      <h2>Registros</h2>
      {rows.isPending && <p role="status">Carregando…</p>}
      {rows.data?.length === 0 && <p className="empty-state">Nenhum registro.</p>}
      <ul className="record-list">{rows.data?.map((row) => <li key={row.id}>
        <div><strong>{label(row)}</strong>
          <p className="muted">{section === 'products' ? `SKU ${String(row.sku)}` : `${String(row.type)} · ${row.active ? 'Ativo' : 'Inativo'}`}</p></div>
        {(mayWrite || section === 'products') && <button className="secondary" onClick={() => setSelected(row)}>{mayWrite ? 'Editar' : 'Embalagens'}</button>}
      </li>)}</ul>
      {[rows.error, productPackages.error, write.error].map((error, index) =>
        error && <p role="alert" key={index}>{error.message}</p>)}
      {write.isSuccess && <p role="status">Operação registrada.</p>}
    </section>
    {mayWrite && <section className="card">
      <h2>{selected ? `Editar ${label(selected)}` : `Novo cadastro`}</h2>
      <form key={selected?.id ?? 'new'} onSubmit={save}>
        <div className="fields">{fields[section].map(([key, text]) => <label key={key}>{text}
          <input name={key} type={numeric(key) ? 'number' : 'text'} step={numeric(key) ? 'any' : undefined}
            defaultValue={String(selected?.[key] ?? '')} required />
        </label>)}
        {section === 'vehicles' && <label className="choice"><input name="active" type="checkbox" defaultChecked={selected?.active !== false} />Ativo</label>}
        </div>
        <div className="actions"><button disabled={write.isPending}>Salvar</button>
          {selected && <button type="button" className="secondary" onClick={() => setSelected(undefined)}>Voltar ao cadastro</button>}</div>
      </form>
    </section>}
    {section === 'products' && selected && <section className="card">
      <h2>Embalagens de {label(selected)}</h2>
      {productPackages.isPending && <p role="status">Carregando embalagens…</p>}
      <ul className="record-list">{productPackages.data?.map((row) => <li key={row.id}><strong>{label(row)}{mayWrite && ` · #${row.id}`}</strong>
        <span>{String(row.weight_kg)} kg por embalagem</span></li>)}</ul>
      {mayWrite && <form onSubmit={savePackage}><div className="fields">{fields.packages.map(([key, text]) =>
        <label key={key}>{text}<input name={key} type={numeric(key) ? 'number' : 'text'}
          step={key === 'units_per_package' ? 1 : numeric(key) ? 'any' : undefined} required /></label>)}
      </div><button disabled={write.isPending}>Adicionar embalagem</button></form>}
    </section>}
  </>
}
