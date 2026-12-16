import { useQuery } from '@tanstack/react-query'
import { z } from 'zod'
import { api } from './api'

const amount = z.union([z.number(), z.string()]).nullable()
const stats = z.object({
  pending_orders: z.number(), processing_plans: z.number(), planned_distance_km: amount, estimated_cost: amount,
  occupancy: z.object({ weight_occupancy_pct: amount, volume_occupancy_pct: amount }),
})
const alerts = z.object({ addresses_to_review: z.number(), unallocated_packages: z.number() })
const number = new Intl.NumberFormat('pt-BR', { maximumFractionDigits: 2 })
const money = new Intl.NumberFormat('pt-BR', { style: 'currency', currency: 'BRL' })
const display = (value: string | number | null, unit: string) => value === null ? 'Sem dados' : `${number.format(Number(value))} ${unit}`

export function Dashboard() {
  const summary = useQuery({ queryKey: ['dashboard'], queryFn: () => api('/dashboard/summary', stats) })
  const warnings = useQuery({ queryKey: ['dashboard-alerts'], queryFn: () => api('/dashboard/alerts', alerts) })
  return <>
    <div className="page-heading"><div><p className="eyebrow">Visão geral</p><h1>Indicadores</h1>
      <p className="muted">Acompanhe o resultado mais recente de cada planejamento.</p></div></div>
    {summary.isPending && <p role="status">Carregando indicadores…</p>}
    {summary.data && <dl className="metrics">
      <div><dt>Pedidos pendentes</dt><dd>{summary.data.pending_orders}</dd></div>
      <div><dt>Planejamentos em processamento</dt><dd>{summary.data.processing_plans}</dd></div>
      <div><dt>Distância planejada</dt><dd>{display(summary.data.planned_distance_km, 'km')}</dd></div>
      <div><dt>Custo estimado</dt><dd>{summary.data.estimated_cost === null ? 'Sem dados' : money.format(Number(summary.data.estimated_cost))}</dd></div>
      <div><dt>Ocupação (peso)</dt><dd>{display(summary.data.occupancy.weight_occupancy_pct, '%')}</dd></div>
      <div><dt>Ocupação (volume)</dt><dd>{display(summary.data.occupancy.volume_occupancy_pct, '%')}</dd></div>
    </dl>}
    {warnings.data && <section className="card"><h2>Pontos de atenção</h2><ul className="record-list">
      <li>{warnings.data.addresses_to_review} endereço(s) para revisar</li>
      <li>{warnings.data.unallocated_packages} embalagem(ns) não alocada(s)</li>
    </ul></section>}
    {(summary.error || warnings.error) && <p role="alert">{(summary.error ?? warnings.error)?.message}</p>}
  </>
}
