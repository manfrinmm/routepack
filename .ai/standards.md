# Convenções de código — RoutePack

Convenções iniciais para a implementação da [arquitetura proposta](../arquitetura_routepack.md). Para dependências, consulte a [stack](tech-stack.md); para invariantes, consulte as [regras de negócio](business-rules.md).

## Nomes e contratos

- Ruby: `snake_case` para arquivos, métodos e atributos; `PascalCase` para classes e módulos.
- TypeScript: `camelCase` para funções e variáveis; `PascalCase` para componentes e tipos. Evite `any` e valide os dados externos antes de usá-los.
- Use os termos do domínio nos identificadores: `Order`, `Address`, `Vehicle`, `PlanningVersion`, `RouteStop`. Mensagens ao usuário devem estar em português.
- Na API REST, mantenha o prefixo `/api/v1`, recursos no plural e campos JSON em `snake_case`. Documente contratos e erros no OpenAPI.
- Explicite a unidade nos campos numéricos (`max_payload_kg`, `total_distance_km`, `estimated_travel_time_min`). Use decimal para valores monetários e inteiros para quantidades de embalagens.

## Organização e erros

- Controllers autenticam, autorizam, validam o contrato e delegam. Regras de alocação ficam no domínio do backend, não em controllers, jobs ou componentes React.
- Mantenha os formatos das APIs do Google nos adaptadores. A interface não deve recalcular custos nem decidir se uma alocação é válida.
- Restrinja consultas e vínculos ao escopo da empresa autenticada. Não inclua credenciais em código, logs ou respostas.
- Retorne erros explícitos. Diferencie falha técnica de resultado parcial ou inviável; não substitua distância, tempo ou custo desconhecidos por zero.

## Testes

- Execute testes, lint e comandos do Rails dentro dos containers do Docker Compose (ex.: `docker compose run --rm api bundle exec rspec`).
- Use RSpec para testar invariantes no backend e use respostas controladas para as APIs externas. Não dependa de chamadas reais ao Google nos testes de domínio.
- Mudanças na alocação devem cobrir os limites afetados: peso e volume, divisão em embalagens inteiras, consolidação, motivos de não alocação e histórico de versões.
