module Routing
  class GoogleHttp
    def initialize(timeout:)
      @timeout = timeout
    end

    def get(url, params:)
      request(:get, url, params: params)
    end

    def post(url, body:, headers:)
      request(:post, url, body: body, headers: headers)
    end

    private

    def request(method, url, params: {}, body: nil, headers: {})
      client = Faraday.new do |connection|
        connection.options.open_timeout = [@timeout, 5].min
        connection.options.timeout = @timeout
        connection.request :json
        connection.response :raise_error
        connection.response :json
      end
      client.public_send(method, url) do |req|
        req.params.update(params)
        req.headers.update(headers)
        req.body = body if body
      end.body
    rescue Faraday::Error => error
      raise ProviderError, "Falha na comunicação com o Google (#{error.class.name.demodulize})."
    end
  end
end
