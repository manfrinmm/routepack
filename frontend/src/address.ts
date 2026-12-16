import { z } from 'zod'

export const addressFields = [
  ['zip_code', 'CEP'], ['street', 'Logradouro'], ['number', 'Número'],
  ['complement', 'Complemento'], ['district', 'Bairro'], ['city', 'Cidade'], ['state', 'UF'],
] as const
export const lookupSchema = z.object({
  zip_code: z.string(), street: z.string().nullable(), district: z.string().nullable(),
  city: z.string().nullable(), state: z.string().nullable(),
})
export const addressSchema = lookupSchema.extend({
  id: z.number(), street: z.string(), number: z.string(), complement: z.string().nullable(),
  city: z.string(), state: z.string(), latitude: z.number().nullable(), longitude: z.number().nullable(),
  ready: z.boolean(), geocoding_status: z.enum(['pending', 'review', 'confirmed', 'failed']),
})
export type Address = z.infer<typeof addressSchema>
export type AddressValues = Record<(typeof addressFields)[number][0], string>

export function addressFromForm(form: FormData) {
  const attributes = Object.fromEntries(addressFields.map(([key]) => [key, String(form.get(key) ?? '').trim()]))
  const latitude = form.get('latitude')
  const longitude = form.get('longitude')
  return {
    ...attributes,
    ...(latitude || longitude ? { coordinates: { latitude, longitude } } : {}),
  }
}

export function addressLabel(address: Address) {
  return `${address.street}, ${address.number} · ${address.city}/${address.state}`
}
