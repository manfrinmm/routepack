class PlanningsController < ApplicationController
  before_action -> { authorize_access(:plan?) }
  before_action :load_planning, except: %i[index create]

  rescue_from Routing::Engine::InvalidInput do |error|
    render_error(error.message, :unprocessable_entity)
  end

  def index
    render json: organization.plannings.order(id: :desc)
  end

  def show
    render json: planning_json
  end

  def create
    @planning = organization.plannings.create!(planning_params.merge(created_by: pundit_user.user))
    render json: planning_json, status: :created
  end

  def update
    @planning.update!(planning_params)
    render json: planning_json
  end

  def add_order
    order = organization.orders.pending.find(params.expect(:order_id))
    @planning.with_lock { @planning.orders << order unless @planning.orders.exists?(order.id) }
    render json: planning_json
  end

  def remove_order
    @planning.with_lock { @planning.orders.delete(@planning.orders.find(params[:order_id])) }
    head :no_content
  end

  def add_vehicle
    vehicle = organization.vehicles.where(active: true).find(params.expect(:vehicle_id))
    @planning.with_lock { @planning.vehicles << vehicle unless @planning.vehicles.exists?(vehicle.id) }
    render json: planning_json
  end

  def remove_vehicle
    @planning.with_lock { @planning.vehicles.delete(@planning.vehicles.find(params[:vehicle_id])) }
    head :no_content
  end

  def validate_selection
    snapshot = selection_snapshot
    render json: { ready: true, addresses_to_review: snapshot.fetch(:orders).filter_map do |order|
      order.fetch(:address).fetch(:id) unless order.fetch(:address).fetch(:ready)
    end.uniq }
  end

  def optimize
    version = @planning.with_lock { PlanningRun.create_version!(@planning, selection_snapshot) }
    PlanningRun.enqueue!(version)
    render json: version, status: :accepted
  rescue PlanningRun::EnqueueError => error
    render_error(error.message, :service_unavailable)
  end

  def versions
    render json: @planning.planning_versions.order(number: :desc)
  end

  private

  def load_planning
    @planning = organization.plannings.find(params[:id])
  end

  def planning_params = params.expect(planning: %i[name planning_date])

  def planning_json
    @planning.as_json.merge(order_ids: @planning.order_ids, vehicle_ids: @planning.vehicle_ids)
  end

  def selection_snapshot
    if @planning.orders.cancelled.exists?
      raise Routing::Engine::InvalidInput, "Remova os pedidos cancelados da seleção."
    end
    snapshot = @planning.input_snapshot
    PlanningRun.validate!(snapshot)
    snapshot
  end
end
