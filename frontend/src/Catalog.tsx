import { useState } from 'react'
import type { FormEvent } from 'react'
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { z } from 'zod'
import { api } from './api'
import type { Session } from './api'
import { ImportOrders } from './ImportOrders'

const rowSchema = z.object({ id: z.number() }).catchall(z.unknown())
const rowsSchema = z.array(rowSchema)
const organizationSchema = z.object({ depot_address_id: z.number().nullable() })
const fields = {
  addresses: [['street', 'Logradouro'], ['number', 'Número'], ['complement', 'Complemento'], ['district', 'Bairro'], ['city', 'Cidade'], ['state', 'Estado'], ['zip_code', 'CEP']],
  products: [['name', 'Nome'], ['sku', 'SKU']],
  orders: [['order_number', 'Número do pedido']],
  vehicles: [['plate', 'Placa'], ['type', 'Tipo'], ['max_payload_kg', 'Capacidade (kg)'], ['internal_length_m', 'Comprimento interno (m)'], ['internal_width_m', 'Largura interna (m)'], ['internal_height_m', 'Altura interna (m)'], ['cost_per_km', 'Custo por km (R$)']],
  packages: [['name', 'Apresentação'], ['units_per_package', 'Unidades por embalagem'], ['weight_kg', 'Peso (kg)'], ['length_m', 'Comprimento (m)'], ['width_m', 'Largura (m)'], ['height_m', 'Altura (m)']],
} as const
const names = { addresses: 'address', products: 'product', orders: 'order', vehicles: 'vehicle' } as const
type Section = keyof typeof names
type Row = z.infer<typeof rowSchema>

const label = (row: Row) => String(row.name ?? row.order_number ?? row.plate ?? `${row.street}, ${row.number} — ${row.city}`)
const numeric = (name: string) => /(?:_m|_kg|_km|_package)$/.test(name)

export function Catalog({ section, title, session }: { section: Section; title: string; session: Session }) {
  const cache = useQueryClient()
  const [selected, setSelected] = useState<Row>()
  const [itemCount, setItemCount] = useState(1)
  const mayWrite = session.role === 'administrator' || (section === 'vehicles' ? session.role === 'coordinator' : session.role === 'planner')
  const rows = useQuery({ queryKey: ['catalog', section], queryFn: () => api(`/${section}`, rowsSchema),
    refetchInterval: section === 'addresses' ? 5_000 : false })
  const addresses = useQuery({ queryKey: ['catalog', 'addresses'], queryFn: () => api('/addresses', rowsSchema), enabled: section === 'orders' })
  const packages = useQuery({ queryKey: ['packages'], queryFn: () => api('/product-packages', rowsSchema), enabled: section === 'orders' })
  const productPackages = useQuery({ queryKey: ['packages', selected?.id], queryFn: () => api(`/products/${selected?.id}/packages`, rowsSchema),
    enabled: section === 'products' && selected !== undefined })
  const organization = useQuery({ queryKey: ['organization'], queryFn: () => api('/organization', organizationSchema),
    enabled: section === 'addresses' && session.role !== 'dispatch' })
  const write = useMutation({
    mutationFn: ({ path, method, body }: { path: string; method: string; body?: unknown }) =>
      api(path, z.unknown(), { method, csrf: session.csrf_token, body }),
    onSuccess: async () => {
      await Promise.all([cache.invalidateQueries({ queryKey: ['catalog'] }), cache.invalidateQueries({ queryKey: ['packages'] }),
        cache.invalidateQueries({ queryKey: ['organization'] })])
    },
  })

  function save(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    const element = event.currentTarget
    const form = new FormData(element)
    const attributes: Record<string, unknown> = Object.fromEntries(form)
    if (section === 'addresses') {
      if (form.get('latitude') || form.get('longitude')) {
        attributes.coordinates = { latitude: form.get('latitude'), longitude: form.get('longitude') }
      }
      delete attributes.latitude
      delete attributes.longitude
    }
    if (section === 'vehicles') attributes.active = form.has('active')
    if (section === 'orders' && !selected) {
      attributes.items = form.getAll('product_package_id').map((id, index) => ({
        product_package_id: Number(id), package_quantity: Number(form.getAll('package_quantity')[index]),
      }))
      delete attributes.product_package_id
      delete attributes.package_quantity
    }
    write.mutate({
      path: selected ? `/${section}/${selected.id}` : `/${section}`, method: selected ? 'PATCH' : 'POST',
      body: { [names[section]]: attributes },
    }, { onSuccess: () => { setSelected(undefined); setItemCount(1); element.reset() } })
  }

  function savePackage(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    const form = event.currentTarget
    write.mutate({ path: `/products/${selected?.id}/packages`, method: 'POST', body: { product_package: Object.fromEntries(new FormData(form)) } },
      { onSuccess: () => form.reset() })
  }

  return <>
    <section className="card">
      <h1>{title}</h1>
      {rows.isPending && <p role="status">Carregando…</p>}
      {rows.data?.length === 0 && <p>Nenhum registro.</p>}
      <ul>{rows.data?.map((row) => <li key={row.id} className="actions">
        <span>{label(row)} {section === 'addresses' && `(${String(row.geocoding_status)})`}
          {organization.data?.depot_address_id === row.id && ' · Depósito padrão'}
        </span>
        {(mayWrite || section === 'products') && <button className="secondary" onClick={() => setSelected(row)}>{mayWrite ? 'Editar' : 'Embalagens'}</button>}
        {mayWrite && section === 'addresses' && <>
          <button className="secondary" disabled={write.isPending} onClick={() => write.mutate({ path: `/addresses/${row.id}/geocode`, method: 'POST' })}>Geocodificar</button>
          {session.role === 'administrator' && row.geocoding_status === 'confirmed' && organization.data?.depot_address_id !== row.id &&
            <button className="secondary" disabled={write.isPending}
              onClick={() => write.mutate({ path: '/organization/depot', method: 'PUT', body: { address_id: row.id } })}>Definir depósito</button>}
        </>}
        {mayWrite && section === 'orders' && row.status !== 'cancelled' &&
          <button className="secondary" disabled={write.isPending} onClick={() => write.mutate({ path: `/orders/${row.id}`, method: 'DELETE' })}>Cancelar pedido</button>}
      </li>)}</ul>
      {[rows.error, addresses.error, packages.error, productPackages.error, organization.error, write.error].map((error, index) =>
        error && <p role="alert" key={index}>{error.message}</p>)}
      {write.isSuccess && <p role="status">Operação registrada.</p>}
    </section>
    {section === 'orders' && mayWrite && <ImportOrders csrf={session.csrf_token} />}
    {mayWrite && <section className="card">
      <h2>{selected ? `Editar ${label(selected)}` : `Novo cadastro`}</h2>
      <form key={selected?.id ?? 'new'} onSubmit={save}>
        <div className="fields">{fields[section].map(([key, text]) => <label key={key}>{text}
          <input name={key} type={numeric(key) ? 'number' : 'text'} step={numeric(key) ? 'any' : undefined}
            defaultValue={String(selected?.[key] ?? '')} required={!['complement', 'district'].includes(key)} />
        </label>)}
        {section === 'addresses' && <>
          <label>Latitude confirmada <input name="latitude" type="number" step="any" min="-90" max="90" /></label>
          <label>Longitude confirmada <input name="longitude" type="number" step="any" min="-180" max="180" /></label>
        </>}
        {section === 'vehicles' && <label className="choice"><input name="active" type="checkbox" defaultChecked={selected?.active !== false} />Ativo</label>}
        {section === 'orders' && <label>Endereço de destino
          <select name="address_id" defaultValue={String(selected?.address_id ?? '')} required>
            <option value="">Selecione</option>{addresses.data?.map((row) => <option value={row.id} key={row.id}>{label(row)}</option>)}
          </select>
        </label>}</div>
        {section === 'orders' && !selected && <>
          {Array.from({ length: itemCount }, (_, index) => <fieldset className="fields" key={index}>
            <legend>Item {index + 1}</legend>
            <label>Apresentação
              <select name="product_package_id" required>
                <option value="">Selecione</option>{packages.data?.map((row) => <option value={row.id} key={row.id}>{label(row)} (#{row.id})</option>)}
              </select>
            </label>
            <label>Embalagens <input name="package_quantity" type="number" step="1" min="1" required /></label>
          </fieldset>)}
          <div className="actions"><button type="button" className="secondary" onClick={() => setItemCount(itemCount + 1)}>Adicionar item</button>
            {itemCount > 1 && <button type="button" className="secondary" onClick={() => setItemCount(itemCount - 1)}>Remover último item</button>}</div>
        </>}
        <div className="actions"><button disabled={write.isPending}>Salvar</button>
          {selected && <button type="button" className="secondary" onClick={() => setSelected(undefined)}>Voltar ao cadastro</button>}</div>
      </form>
    </section>}
    {section === 'products' && selected && <section className="card">
      <h2>Apresentações de {label(selected)}</h2>
      <ul>{productPackages.data?.map((row) => <li key={row.id}>{label(row)}</li>)}</ul>
      {mayWrite && <form onSubmit={savePackage}><div className="fields">{fields.packages.map(([key, text]) =>
        <label key={key}>{text}<input name={key} type={numeric(key) ? 'number' : 'text'}
          step={key === 'units_per_package' ? 1 : numeric(key) ? 'any' : undefined} required /></label>)}
      </div><button disabled={write.isPending}>Adicionar apresentação</button></form>}
    </section>}
  </>
}
