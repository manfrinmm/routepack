import { useRef, useState } from 'react'
import { useMutation, useQueryClient } from '@tanstack/react-query'
import { z } from 'zod'
import { api } from './api'
import { addressFields, lookupSchema } from './address'
import type { Address, AddressValues } from './address'

const autofillFields = ['street', 'district', 'city', 'state'] as const
const statuses = {
  pending: 'Aguardando geocodificação', review: 'Coordenadas precisam de revisão',
  confirmed: 'Coordenadas confirmadas', failed: 'Falha na geocodificação',
}

export function AddressStatus({ address }: { address: Address }) {
  return <span className="badge" data-tone={address.ready ? 'success' : 'warning'}>{statuses[address.geocoding_status]}</span>
}

export function AddressFields({ address, legend, csrf, optional = false }: {
  address?: Address; legend: string; csrf: string; optional?: boolean
}) {
  const cache = useQueryClient()
  const [values, setValues] = useState<AddressValues>({
    zip_code: address?.zip_code ?? '', street: address?.street ?? '', number: address?.number ?? '',
    complement: address?.complement ?? '', district: address?.district ?? '', city: address?.city ?? '', state: address?.state ?? '',
  })
  const [feedback, setFeedback] = useState('')
  const [lookingUp, setLookingUp] = useState(false)
  const request = useRef(0)
  const fieldsRequired = !optional || Object.values(values).some((value) => value.trim() !== '')
  const addressEdited = address && addressFields.some(([key]) => values[key].trim() !== (address[key] ?? ''))
  const geocode = useMutation({
    mutationFn: (id: number) => api(`/addresses/${id}/geocode`, z.unknown(), { method: 'POST', csrf }),
    onSuccess: async () => {
      await Promise.all(['orders', 'organization', 'depot'].map((key) => cache.invalidateQueries({ queryKey: [key] })))
    },
  })

  async function lookup() {
    const zip = values.zip_code.trim()
    if (!/^[0-9]{5}-?[0-9]{3}$/.test(zip)) {
      setFeedback('Informe um CEP de oito dígitos para consultar.')
      return
    }

    const id = ++request.current
    setLookingUp(true)
    setFeedback('')
    try {
      const result = await api(`/postal-codes/${zip.replace('-', '')}`, lookupSchema)
      if (id !== request.current) return
      setValues((current) => {
        const next = { ...current }
        for (const key of autofillFields) {
          if (current[key] === values[key] && result[key]) next[key] = result[key]
        }
        return next
      })
      setFeedback(autofillFields.every((key) => result[key])
        ? 'Endereço localizado. Confira os dados e informe o número.'
        : 'Consulta retornou dados incompletos. Complete o endereço manualmente.')
    } catch (error) {
      if (id === request.current) setFeedback(error instanceof Error ? error.message : 'Não foi possível consultar o CEP. Preencha manualmente.')
    } finally {
      if (id === request.current) setLookingUp(false)
    }
  }

  return <fieldset className="form-group">
    <legend>{legend}</legend>
    <div className="fields address-fields">{addressFields.map(([key, text]) => <div key={key} className={key === 'street' ? 'field-wide' : undefined}>
      <label>{text}
      <input name={key} value={values[key]} required={fieldsRequired && key !== 'complement' && key !== 'district'}
        maxLength={key === 'state' ? 2 : key === 'zip_code' ? 9 : undefined}
        inputMode={key === 'zip_code' ? 'numeric' : undefined}
        onChange={(event) => {
          const value = event.target.value
          if (key === 'zip_code') {
            request.current += 1
            setLookingUp(false)
            setFeedback('')
          }
          setValues((current) => ({ ...current, [key]: key === 'state' ? value.toUpperCase() : value }))
        }} /></label>
      {key === 'zip_code' && <button type="button" className="secondary" disabled={lookingUp} onClick={() => void lookup()}>
        {lookingUp ? 'Consultando…' : 'Consultar CEP'}
      </button>}
    </div>)}</div>
    {feedback && <p className="notice" role="status">{feedback}</p>}
    {address && !addressEdited && <div className="actions">
      <AddressStatus address={address} />
      {!address.ready && <button className="secondary" type="button" disabled={geocode.isPending}
        onClick={() => geocode.mutate(address.id)}>Tentar geocodificar novamente</button>}
      {address.latitude !== null && address.longitude !== null &&
        <span className="muted">{address.latitude}, {address.longitude}</span>}
    </div>}
    {geocode.isSuccess && <p role="status">Solicitação de geocodificação registrada.</p>}
    {geocode.error && <p role="alert">{geocode.error.message}</p>}
    {fieldsRequired && <details>
      <summary>Confirmar coordenadas manualmente</summary>
      <div className="fields">
        <label>Latitude <input name="latitude" type="number" step="any" min="-90" max="90" /></label>
        <label>Longitude <input name="longitude" type="number" step="any" min="-180" max="180" /></label>
      </div>
    </details>}
  </fieldset>
}
