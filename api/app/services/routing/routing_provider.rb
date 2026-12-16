module Routing
  class RoutingProvider
    MATRIX_URL = "https://routes.googleapis.com/distanceMatrix/v2:computeRouteMatrix"
    ROUTES_URL = "https://routes.googleapis.com/directions/v2:computeRoutes"
    DRIVE_OPTIONS = { travelMode: "DRIVE", routingPreference: "TRAFFIC_UNAWARE" }.freeze

    def initialize(http:, api_key: ENV["GOOGLE_MAPS_SERVER_KEY"])
      @http = http
      @api_key = api_key.presence || raise(ProviderError, "A chave da Routes API não foi configurada.")
    end

    def matrix(locations)
      groups = locations.each_slice(20).to_a
      groups.product(groups).each_with_object({}) do |(origins, destinations), matrix|
        body = DRIVE_OPTIONS.merge(
          origins: origins.map { |location| { waypoint: waypoint(location) } },
          destinations: destinations.map { |location| { waypoint: waypoint(location) } }
        )
        entries = @http.post(MATRIX_URL, body: body, headers: headers("originIndex,destinationIndex,status,condition,distanceMeters,duration"))
        seen = {}
        raise ProviderError, "Resposta inválida da matriz rodoviária." unless entries.is_a?(Array)

        entries.each do |entry|
          origin = origins.fetch(index(entry, "originIndex", origins.length)).fetch(:id)
          destination = destinations.fetch(index(entry, "destinationIndex", destinations.length)).fetch(:id)
          key = [origin, destination]
          raise ProviderError, "Trecho repetido na matriz rodoviária." if seen[key]

          seen[key] = true
          next if entry.fetch("condition", nil) == "ROUTE_NOT_FOUND"
          unless entry.fetch("condition", nil) == "ROUTE_EXISTS" && entry.dig("status", "code").to_i.zero?
            raise ProviderError, "O Google retornou um erro em um trecho da matriz."
          end
          if origin == destination
            next
          end
          metres = entry.fetch("distanceMeters")
          duration = entry.fetch("duration")
          unless metres.is_a?(Integer) && metres >= 0 && duration.match?(/\A[0-9]+(?:\.[0-9]+)?s\z/)
            raise ProviderError, "Indicadores inválidos na matriz rodoviária."
          end
          matrix[key] = { distance_m: metres, duration_s: BigDecimal(duration.delete_suffix("s")) }
        end
        raise ProviderError, "O Google retornou uma matriz rodoviária incompleta." unless seen.length == origins.length * destinations.length
      end
    rescue KeyError, TypeError, NoMethodError
      raise ProviderError, "Resposta inválida da matriz rodoviária."
    end

    def polylines(locations)
      return [] if locations.map { |location| location.fetch(:id) }.uniq.one?

      (0...(locations.length - 1)).step(26).filter_map do |offset|
        points = locations.slice(offset, 27)
        next if points.map { |point| point.fetch(:id) }.uniq.one?

        body = DRIVE_OPTIONS.merge(origin: waypoint(points.first), destination: waypoint(points.last),
          intermediates: points[1...-1].map { |location| waypoint(location) })
        data = @http.post(ROUTES_URL, body: body, headers: headers("routes.polyline.encodedPolyline"))
        data.fetch("routes").fetch(0).fetch("polyline").fetch("encodedPolyline")
      end
    rescue KeyError, IndexError, TypeError
      raise ProviderError, "O Google não retornou o traçado para a sequência planejada."
    end

    private

    def index(entry, field, size)
      value = entry.fetch(field, 0)
      raise ProviderError, "Índice inválido na matriz rodoviária." unless value.is_a?(Integer) && value.between?(0, size - 1)

      value
    end

    def headers(mask) = { "X-Goog-Api-Key" => @api_key, "X-Goog-FieldMask" => mask }

    def waypoint(location)
      { location: { latLng: { latitude: location.fetch(:latitude), longitude: location.fetch(:longitude) } } }
    end
  end
end
