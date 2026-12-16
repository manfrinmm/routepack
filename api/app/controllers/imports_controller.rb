class ImportsController < ApplicationController
  MAX_UPLOAD_SIZE = 2.megabytes

  def create
    authorize_access(:catalog_write?)
    upload = params[:file]
    unless upload.is_a?(ActionDispatch::Http::UploadedFile) && upload.size.between?(1, MAX_UPLOAD_SIZE) &&
      %w[.csv .xlsx].include?(File.extname(upload.original_filename).downcase)
      return render_error("Envie um arquivo CSV ou XLSX de até 2 MB.", :unprocessable_content)
    end

    batch = ImportBatch.create!(organization: organization, filename: File.basename(upload.original_filename),
      status: :processing, file_payload: upload.read)
    job = ImportOrdersJob.perform_later(batch.id)
    raise ActiveJob::EnqueueError unless job

    render json: batch.as_json(except: :file_payload), status: :accepted
  rescue ActiveJob::EnqueueError, RedisClient::Error => error
    Rails.logger.error("ImportBatch #{batch.id}: falha ao enfileirar (#{error.class}).")
    message = "Não foi possível iniciar a importação."
    batch.update!(status: :failed, diagnostics: [{ message: message }], file_payload: nil)
    render_error(message, :service_unavailable)
  end

  def show
    authorize_access(:catalog_read?)
    batch = ImportBatch.where(organization: organization).find(params[:id])
    render json: batch.as_json(except: :file_payload)
  end
end
