module PlanningRun
  class EnqueueError < StandardError; end

  def self.validate!(snapshot)
    data = snapshot.deep_symbolize_keys
    raise Routing::Engine::InvalidInput, "Defina o depósito padrão com coordenadas confirmadas." unless data[:depot]

    Routing::Engine.new(**data)
  end

  def self.create_version!(planning, snapshot, source: :optimization)
    number = planning.planning_versions.maximum(:number).to_i + 1
    planning.planning_versions.create!(number: number, status: :processing, source: source, snapshot: snapshot)
  end

  def self.enqueue!(version, manual_routes = nil)
    job = OptimizePlanningJob.perform_later(version.id, manual_routes)
    raise EnqueueError unless job
  rescue ActiveJob::EnqueueError, RedisClient::Error, EnqueueError => error
    Rails.logger.error("PlanningVersion #{version.id}: falha ao enfileirar (#{error.class}).")
    message = "Não foi possível iniciar a otimização."
    version.update!(status: :failed, error: message)
    raise EnqueueError, message
  end
end
