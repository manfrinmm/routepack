require "net/http"

module BrasilCep
  class NotFound < StandardError; end
  class Unavailable < StandardError; end

  def self.lookup(zip)
    uri = URI("https://brasilapi.com.br/api/cep/v1/#{zip}")
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 3, read_timeout: 4) do |http|
      http.get(uri.request_uri, "Accept" => "application/json")
    end
    raise NotFound if response.is_a?(Net::HTTPNotFound)
    raise Unavailable, "HTTP #{response.code}" unless response.is_a?(Net::HTTPOK)

    payload = JSON.parse(response.body)
    unless payload.is_a?(Hash) && payload["cep"] == zip && %w[street neighborhood city state].all? { |key| payload[key].nil? || payload[key].is_a?(String) }
      raise Unavailable, "resposta inválida"
    end

    { zip_code: zip, street: payload["street"], district: payload["neighborhood"], city: payload["city"], state: payload["state"] }
  rescue JSON::ParserError, SocketError, IOError, SystemCallError, Timeout::Error, OpenSSL::SSL::SSLError => error
    raise Unavailable, error.class.name
  end
end
