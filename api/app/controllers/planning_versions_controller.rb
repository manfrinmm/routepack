class PlanningVersionsController < ApplicationController
  before_action :load_version, except: :approved
  before_action :authorize_visibility, only: %i[show routes unallocated_orders export download]

  def show
    render json: @version.as_json(include: :planning_attempts)
  end

  def approved
    render json: PlanningVersion.where(planning: organization.plannings).where.not(approved_at: nil)
      .order(approved_at: :desc).as_json(only: %i[id planning_id number status approved_at error])
  end

  def routes
    render_result("routes")
  end

  def unallocated_orders
    render_result("unallocated_orders")
  end

  def reoptimize
    authorize_access(:plan?)
    version = @version.planning.with_lock do
      PlanningRun.create_version!(@version.planning, @version.snapshot)
    end
    PlanningRun.enqueue!(version)
    render json: version, status: :accepted
  rescue PlanningRun::EnqueueError => error
    render_error(error.message, :service_unavailable)
  end

  def adjustments
    authorize_access(:plan?)
    return render_error("Ajustes exigem uma versão com rotas.", :conflict) unless @version.complete? || @version.partial?

    routes = params.expect(routes: [[:vehicle_id, { stops: [[:address_id, { packages: [%i[order_item_id package_quantity]] }]] }]])
    begin
      adjustments = routes.map do |route|
        { "vehicle_id" => Integer(route.expect(:vehicle_id).to_s, 10),
          "stops" => route.expect(stops: [[:address_id, { packages: [%i[order_item_id package_quantity]] }]]).map do |stop|
            { "address_id" => Integer(stop.expect(:address_id).to_s, 10),
              "packages" => stop.expect(packages: [%i[order_item_id package_quantity]]).map do |item|
                { "order_item_id" => Integer(item.expect(:order_item_id).to_s, 10),
                  "package_quantity" => Integer(item.expect(:package_quantity).to_s, 10) }
              end }
          end }
      end
    rescue ArgumentError
      return render_error("Identificadores e quantidades devem ser inteiros.", :unprocessable_content)
    end
    version = @version.planning.with_lock do
      PlanningRun.create_version!(@version.planning, @version.snapshot, source: :manual)
    end
    PlanningRun.enqueue!(version, adjustments)
    render json: version, status: :accepted
  rescue PlanningRun::EnqueueError => error
    render_error(error.message, :service_unavailable)
  end

  def approve
    authorize_access(:approve?)
    @version.with_lock do
      unless @version.complete? || (@version.partial? && params[:confirm_partial] == true)
        return render_error("A versão não pode ser aprovada sem um plano completo ou confirmação do plano parcial.", :unprocessable_entity)
      end

      @version.update!(approved_at: Time.current, approved_by: pundit_user.user) unless @version.approved_at
    end
    render json: @version
  end

  def export
    return render_error("O romaneio está disponível após a aprovação.", :conflict) unless @version.approved_at

    enqueue = false
    export = @version.with_lock do
      record = PlanningExport.find_or_initialize_by(planning_version: @version)
      if record.new_record? || record.failed?
        record.update!(status: :processing)
        enqueue = true
      end
      record
    end
    raise ActiveJob::EnqueueError if enqueue && !ExportPlanningJob.perform_later(export.id)

    render json: { status: export.status, download_url: "/api/v1/planning-versions/#{@version.id}/export" },
      status: export.complete? ? :ok : :accepted
  rescue RedisClient::Error, ActiveJob::EnqueueError => error
    Rails.logger.error("PlanningExport #{export.id}: falha ao enfileirar (#{error.class}).")
    export.update!(status: :failed)
    render_error("Não foi possível iniciar a exportação.", :service_unavailable)
  end

  def download
    return render_error("O romaneio está disponível após a aprovação.", :conflict) unless @version.approved_at

    export = PlanningExport.find_by!(planning_version: @version)
    if export.processing?
      return render json: { status: export.status }, status: :accepted
    end
    return render_error("Não foi possível gerar o romaneio.", :unprocessable_content) unless export.complete?

    send_data export.csv, filename: "romaneio-#{@version.id}.csv", type: "text/csv; charset=utf-8"
  end

  private

  def load_version
    @version = PlanningVersion.where(planning: organization.plannings).find(params[:id])
  end

  def authorize_visibility
    authorize_access(:plan?) unless @version.approved_at
  end

  def render_result(field)
    return render_error("A versão ainda não tem resultado.", :conflict) unless @version.result

    render json: @version.result.fetch(field)
  end
end
