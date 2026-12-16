class DashboardController < ApplicationController
  before_action -> { authorize_access(:plan?) }

  def summary
    versions = latest_versions
    results = versions.filter_map(&:result)
    render json: {
      pending_orders: organization.orders.pending.count,
      processing_plans: versions.count(&:processing?),
      planned_distance_km: total(results, "total_distance_km"),
      estimated_cost: total(results, "total_cost"),
      occupancy: occupancy(results)
    }
  end

  def alerts
    render json: {
      addresses_to_review: organization.addresses.where.not(geocoding_status: :confirmed).count,
      unallocated_packages: latest_versions.filter_map(&:result).sum do |result|
        result.fetch("unallocated_orders").sum { |item| item.fetch("package_quantity") }
      end
    }
  end

  def fleet_occupancy
    render json: occupancy(latest_versions.filter_map(&:result))
  end

  def recent_plans
    render json: organization.plannings.order(created_at: :desc).limit(10)
  end

  private

  def latest_versions
    PlanningVersion.where(planning: organization.plannings)
      .select("DISTINCT ON (planning_id) planning_versions.*").order(:planning_id, number: :desc)
  end

  def total(results, metric)
    return if results.empty?

    results.sum { |result| BigDecimal(result.fetch(metric).to_s) }
  end

  def occupancy(results)
    routes = results.flat_map { |result| result.fetch("routes") }
    %w[weight_occupancy_pct volume_occupancy_pct].to_h do |field|
      [field, routes.empty? ? nil : total(routes, field) / routes.size]
    end
  end
end
