require "csv"

class ExportPlanningJob < ApplicationJob
  def perform(export_id)
    export = PlanningExport.find(export_id)
    export.with_lock do
      return unless export.processing?

      csv = CSV.generate do |rows|
        rows << %w[veiculo_id parada endereco_id pedido_id apresentacao_id quantidade_embalagens]
        export.planning_version.result.fetch("routes").each do |route|
          route.fetch("stops").each do |stop|
            stop.fetch("orders").each do |order|
              order.fetch("packages").each do |package|
                rows << [route.fetch("vehicle_id"), stop.fetch("sequence"), stop.fetch("address_id"),
                  order.fetch("order_id"), package.fetch("product_package_id"), package.fetch("package_quantity")]
              end
            end
          end
        end
      end
      export.update!(status: :complete, csv: csv)
    rescue KeyError, TypeError => error
      Rails.logger.error("PlanningExport #{export.id}: resultado inválido (#{error.class}).")
      export.update!(status: :failed)
    end
  end
end
