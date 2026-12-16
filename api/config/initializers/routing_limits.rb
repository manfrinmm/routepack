Rails.application.config.x.routing.tap do |limits|
  limits.total_timeout_s = Integer(ENV.fetch("ROUTEPACK_TOTAL_TIMEOUT_S", "90"), 10)
  limits.solver_timeout_s = Integer(ENV.fetch("ROUTEPACK_SOLVER_TIMEOUT_S", "20"), 10)
  limits.max_attempts = Integer(ENV.fetch("ROUTEPACK_MAX_ATTEMPTS", "3"), 10)
  unless limits.max_attempts.between?(1, 3) && limits.solver_timeout_s.positive? &&
      limits.total_timeout_s > limits.solver_timeout_s
    raise ArgumentError, "Limites de roteirização inválidos: use 1 a 3 tentativas e tempo total maior que o tempo do solver."
  end
end
