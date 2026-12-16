class PostalCodesController < ApplicationController
  def show
    authorize_access(:catalog_write?)
    zip = params[:zip_code].to_s
    return render_error("Informe um CEP de oito dígitos.", :bad_request) unless zip.match?(/\A[0-9]{5}-?[0-9]{3}\z/)

    render json: BrasilCep.lookup(zip.delete("-"))
  rescue BrasilCep::NotFound
    render_error("CEP não encontrado. Preencha o endereço manualmente.", :not_found)
  rescue BrasilCep::Unavailable => error
    Rails.logger.warn("BrasilAPI CEP: #{error.message}")
    render_error("Consulta de CEP indisponível. Preencha o endereço manualmente.", :service_unavailable)
  end
end
