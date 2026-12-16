import { useEffect } from 'react'
import { APIProvider, Map, useMap, useMapsLibrary } from '@vis.gl/react-google-maps'

type Point = { latitude: number; longitude: number }

function Lines({ paths }: { paths: string[] }) {
  const map = useMap()
  const geometry = useMapsLibrary('geometry')
  const maps = useMapsLibrary('maps')
  const core = useMapsLibrary('core')
  useEffect(() => {
    if (!map || !geometry || !maps || !core) return

    const bounds = new core.LatLngBounds()
    const lines = paths.map((encoded) => {
      const path = geometry.encoding.decodePath(encoded)
      path.forEach((point) => bounds.extend(point))
      return new maps.Polyline({ path, map, strokeColor: '#066556', strokeWeight: 5 })
    })
    if (!bounds.isEmpty()) map.fitBounds(bounds)
    return () => lines.forEach((line) => line.setMap(null))
  }, [map, geometry, maps, core, paths])
  return null
}

export function RouteMap({ paths, depot }: { paths: string[]; depot: Point }) {
  const apiKey: string | undefined = import.meta.env.VITE_GOOGLE_MAPS_BROWSER_KEY
  if (!apiKey || paths.length === 0) return null

  return <div className="route-map" role="region" aria-label="Mapa da rota"><APIProvider apiKey={apiKey}>
    <Map style={{ height: '22rem' }} defaultCenter={{ lat: depot.latitude, lng: depot.longitude }} defaultZoom={10}>
      <Lines paths={paths} />
    </Map>
  </APIProvider></div>
}
