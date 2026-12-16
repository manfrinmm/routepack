module Routing
  class GeocodingProvider
    def initialize(http: GoogleHttp.new(timeout: 10), api_key: ENV["GOOGLE_MAPS_SERVER_KEY"])
      @http = http
      @api_key = api_key.presence || raise(ProviderError, "A chave da API de geocodificação não foi configurada.")
    end

    def geocode(address)
      query = %i[street number district city state zip_code].filter_map { |field| address.public_send(field).presence }.join(", ")
      data = @http.get("https://maps.googleapis.com/maps/api/geocode/json",
        params: { address: "#{query}, Brasil", language: "pt-BR", key: @api_key })
      return if data.fetch("status") == "ZERO_RESULTS"
      raise ProviderError, "O Google não conseguiu geocodificar o endereço." unless data.fetch("status") == "OK"

      results = data.fetch("results")
      result = results.fetch(0)
      geometry = result.fetch("geometry")
      location = geometry.fetch("location")
      {
        latitude: location.fetch("lat"), longitude: location.fetch("lng"),
        formatted_address: result.fetch("formatted_address"), place_id: result.fetch("place_id"),
        location_type: geometry.fetch("location_type"),
        confirmed: results.one? && !result["partial_match"] && geometry.fetch("location_type") == "ROOFTOP"
      }
    rescue KeyError, IndexError, TypeError
      raise ProviderError, "Resposta inválida da API de geocodificação."
    end
  end
end
