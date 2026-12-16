import { useEffect, useRef, useState } from 'react'
import type { FormEvent } from 'react'
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { z } from 'zod'
import { AddressFields, AddressStatus } from './AddressFields'
import { addressFromForm, addressLabel, addressSchema } from './address'
import { ImportOrders } from './ImportOrders'
import { api } from './api'
import type { Session } from './api'

const productSchema = z.object({ id: z.number(), name: z.string() })
const packageSchema = productSchema.extend({ product_id: z.number(), weight_kg: z.union([z.number(), z.string()]) })
const itemSchema = z.object({ id: z.number(), product_package_id: z.number(), total_weight_kg: z.string() })
const orderSchema = z.object({
  id: z.number(), order_number: z.string(), status: z.string(), address: addressSchema, items: z.array(itemSchema),
  geocoding_error: z.string().optional(),
})
type Order = z.infer<typeof orderSchema>
type Product = z.infer<typeof productSchema>
type Package = z.infer<typeof packageSchema>
type Item = { key: string; id?: number; productId: string; packageId: string; kg: string }
const formatWeight = new Intl.NumberFormat('pt-BR', { maximumFractionDigits: 6 })

function OrderForm({ order, products, packages, session, exit }: {
  order?: Order; products: Product[]; packages: Package[]; session: Session; exit: (notice?: string) => void
}) {
  const cache = useQueryClient()
  const orderNumber = useRef<HTMLInputElement>(null)
  useEffect(() => { orderNumber.current?.focus() }, [])
  const newItem = (): Item => ({ key: crypto.randomUUID(), productId: '', packageId: '', kg: '' })
  const [items, setItems] = useState<Item[]>(() => order?.items.map((item) => ({
    key: String(item.id), id: item.id, productId: String(packages.find((entry) => entry.id === item.product_package_id)?.product_id ?? ''),
    packageId: String(item.product_package_id), kg: item.total_weight_kg,
  })) ?? [newItem()])
  const total = items.reduce((sum, item) => sum + Number(item.kg), 0)
  const originalItems = order?.items ?? []
  const save = useMutation({
    mutationFn: (form: FormData) => api(order ? `/orders/${order.id}` : '/orders', orderSchema, {
      method: order ? 'PATCH' : 'POST', csrf: session.csrf_token, body: { order: {
        order_number: String(form.get('order_number') ?? '').trim(), address: addressFromForm(form),
        items: [
          ...items.map((item) => {
            const original = originalItems.find((entry) => entry.id === item.id)
            if (original && String(original.product_package_id) === item.packageId && original.total_weight_kg === item.kg) {
              return { id: original.id }
            }
            return { id: item.id, product_package_id: Number(item.packageId), total_weight_kg: item.kg }
          }),
          ...originalItems.filter((item) => !items.some((entry) => entry.id === item.id)).map((item) => ({ id: item.id, _destroy: true })),
        ],
      } },
    }),
    onSuccess: async (result) => {
      await Promise.all(['orders', 'planning-orders', 'dashboard'].map((key) => cache.invalidateQueries({ queryKey: [key] })))
      exit(result.geocoding_error ?? 'Pedido salvo.')
    },
  })

  function update(key: string, attrs: Partial<Item>) {
    setItems((current) => current.map((item) => item.key === key ? { ...item, ...attrs } : item))
  }

  function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    save.mutate(new FormData(event.currentTarget))
  }

  return <section className="card">
    <h2>{order ? `Editar pedido ${order.order_number}` : 'Novo pedido'}</h2>
    <form onSubmit={submit}>
      <label>Número do pedido <input ref={orderNumber} name="order_number" defaultValue={order?.order_number} required /></label>
      <AddressFields legend="Endereço de entrega" address={order?.address} csrf={session.csrf_token} />
      <fieldset className="form-group">
        <legend>Produtos e embalagens</legend>
        <p className="muted">Informe o peso total da linha. O valor precisa corresponder a embalagens inteiras.</p>
        {packages.length === 0 && <p className="notice">Cadastre ao menos um produto com embalagem para salvar um pedido.</p>}
        {items.map((item, index) => {
          const options = packages.filter((entry) => String(entry.product_id) === item.productId)
          const selected = options.find((entry) => String(entry.id) === item.packageId)
          return <fieldset className="order-line" key={item.key}>
            <legend>Item {index + 1}</legend>
            <div className="fields">
              <label>Produto <select value={item.productId} required onChange={(event) => update(item.key, { productId: event.target.value, packageId: '' })}>
                <option value="">Selecione</option>
                {products.map((product) => <option value={product.id} key={product.id}>{product.name}</option>)}
              </select></label>
              <label>Embalagem <select value={item.packageId} required disabled={!item.productId}
                onChange={(event) => update(item.key, { packageId: event.target.value })}>
                <option value="">Selecione</option>
                {options.map((entry) => <option value={entry.id} key={entry.id}>{entry.name} · {formatWeight.format(Number(entry.weight_kg))} kg</option>)}
              </select></label>
              <label>Peso total (kg) <input type="number" step="any" min="0.000001" required value={item.kg}
                onChange={(event) => update(item.key, { kg: event.target.value })} /></label>
            </div>
            {item.productId && options.length === 0 && <p className="notice">Cadastre uma embalagem para este produto antes de incluí-lo.</p>}
            {selected && <p className="muted">{formatWeight.format(Number(selected.weight_kg))} kg por embalagem</p>}
            {items.length > 1 && <button type="button" className="secondary" onClick={() => setItems((current) => current.filter((entry) => entry.key !== item.key))}>
              Remover item {index + 1}
            </button>}
          </fieldset>
        })}
        <div className="actions space-between">
          <button type="button" className="secondary" onClick={() => setItems((current) => [...current, newItem()])}>Adicionar item</button>
          <strong>Total do pedido: {formatWeight.format(total)} kg</strong>
        </div>
      </fieldset>
      {save.error && <p role="alert">{save.error.message}</p>}
      <div className="actions"><button disabled={save.isPending || packages.length === 0}>{save.isPending ? 'Salvando…' : 'Salvar pedido'}</button>
        <button type="button" className="secondary" onClick={() => exit()}>Voltar aos pedidos</button></div>
    </form>
  </section>
}

export function Orders({ session }: { session: Session }) {
  const cache = useQueryClient()
  const [editing, setEditing] = useState<number | 'new'>()
  const [notice, setNotice] = useState('')
  const mayWrite = session.role === 'administrator' || session.role === 'planner'
  const orders = useQuery({
    queryKey: ['orders'], queryFn: () => api('/orders', z.array(orderSchema)),
    refetchInterval: (query) => query.state.data?.some((order) => order.address.geocoding_status === 'pending') ? 5_000 : false,
  })
  const products = useQuery({ queryKey: ['order-products'], queryFn: () => api('/products', z.array(productSchema)), enabled: mayWrite && editing !== undefined })
  const packages = useQuery({ queryKey: ['packages'], queryFn: () => api('/product-packages', z.array(packageSchema)), enabled: mayWrite && editing !== undefined })
  const cancel = useMutation({
    mutationFn: (id: number) => api(`/orders/${id}`, z.void(), { method: 'DELETE', csrf: session.csrf_token }),
    onSuccess: async () => {
      setNotice('Pedido cancelado.')
      await Promise.all(['orders', 'planning-orders', 'dashboard'].map((key) => cache.invalidateQueries({ queryKey: [key] })))
    },
  })
  const selected = orders.data?.find((order) => order.id === editing)

  return <>
    <div className="page-heading"><div><p className="eyebrow">Operação</p><h1>Pedidos</h1>
      <p className="muted">Gerencie destinos, produtos e peso das entregas.</p></div>
      {mayWrite && editing === undefined && <button onClick={() => { setNotice(''); setEditing('new') }}>Novo pedido</button>}
    </div>
    {notice && <p className="notice" role="status">{notice}</p>}
    {[orders.error, products.error, packages.error, cancel.error].map((error, index) => error && <p key={index} role="alert">{error.message}</p>)}
    {mayWrite && editing !== undefined && <>
      {products.data && packages.data && (editing === 'new' || selected) ? <OrderForm key={editing}
        order={selected} products={products.data} packages={packages.data} session={session}
        exit={(message) => { setNotice(message ?? ''); setEditing(undefined) }} /> : <section className="card">
          {(products.isPending || packages.isPending) && <p role="status">Carregando catálogo…</p>}
          <button className="secondary" onClick={() => setEditing(undefined)}>Voltar aos pedidos</button>
        </section>}
    </>}
    {editing === undefined && <>
      <section className="card">
        <h2>Entregas cadastradas</h2>
        {orders.isPending && <p role="status">Carregando pedidos…</p>}
        {orders.data?.length === 0 && <p className="empty-state">Nenhum pedido cadastrado.</p>}
        <ul className="record-list">{orders.data?.map((order) => <li key={order.id}>
          <div><strong>{order.order_number}</strong><p className="muted">{addressLabel(order.address)}{mayWrite && ` · Destino #${order.address.id}`}</p>
            <AddressStatus address={order.address} /> {order.status === 'cancelled' && <span className="badge">Cancelado</span>}</div>
          <div className="actions">
            {mayWrite && <button className="secondary" onClick={() => { setNotice(''); setEditing(order.id) }}>Editar</button>}
            {mayWrite && order.status !== 'cancelled' && <button className="secondary" disabled={cancel.isPending}
              onClick={() => cancel.mutate(order.id)}>Cancelar pedido</button>}
          </div>
        </li>)}</ul>
      </section>
      {mayWrite && <ImportOrders csrf={session.csrf_token} />}
    </>}
  </>
}
