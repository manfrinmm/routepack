# Decisões de arquitetura — RoutePack

Registro das decisões do MVP descritas na [arquitetura proposta](../arquitetura_routepack.md). A [stack](tech-stack.md) registra as tecnologias; as [regras de negócio](business-rules.md) descrevem o comportamento do domínio.

## ADR-001 — Aplicação em três camadas

**Contexto:** o MVP precisa de uma interface de planejamento, uma fonte única para as regras e histórico consultável.

**Decisão:** frontend React com TypeScript, backend Ruby on Rails API e PostgreSQL com PostGIS. O frontend consome a API REST e exibe os resultados; o Rails aplica autorização por papéis e centraliza as regras. Operações demoradas, como otimização, importação e exportação, usam jobs Sidekiq com Redis.

**Consequência:** o frontend pode acompanhar a versão em processamento sem bloquear a interface. O backend permanece responsável por validar os resultados.

## ADR-002 — Cálculos de roteirização na Google Maps Platform

**Contexto:** o motor precisa geocodificar endereços, obter distâncias e tempos rodoviários e distribuir pedidos entre veículos.

**Decisão:** integrar Geocoding API via `GeocodingProvider`, Routes API via `RoutingProvider` e Route Optimization API via `RouteSolver`. A Routes API fornece a matriz e o traçado; o otimizador usa a matriz para propor alocação e sequência. O domínio valida a proposta e calcula os indicadores; Maps JavaScript API apenas exibe a rota.

**Consequência:** formatos e falhas do provedor ficam nos adaptadores. A prova de conceito deve confirmar divisão condicionada, consolidação, desempates e planos parciais. OR-Tools só será avaliado se o otimizador do Google não representar as regras.

## ADR-003 — Endereço como destino e capacidade agregada

**Contexto:** o MVP organiza transporte sem cadastro de clientes, módulo de entregas ou cubagem 3D.

**Decisão:** cada pedido referencia um endereço da própria empresa, que também cadastra seu depósito padrão. A rota consolida paradas por `address_id`. O veículo fornece capacidade de peso e volume, custo/km e situação cadastral; não existe gestão de disponibilidade ou de restrições operacionais.

**Consequência:** o motor não garante encaixe físico. Coordenadas e `place_id` auxiliam na geocodificação, mas não substituem a identidade do endereço.

## ADR-004 — Planejamento versionado

**Contexto:** alterações cadastrais, de seleção ou de alocação não podem reescrever um resultado anterior.

**Decisão:** no início de cada execução, registrar os dados utilizados na versão. Registrar tentativas e diagnósticos. Ajustes manuais e reotimizações criam novas versões, mantendo as anteriores consultáveis.

**Consequência:** o planejamento atual e o histórico são independentes. A persistência de dados retornados pelo Google precisa respeitar as condições de armazenamento aplicáveis, a validar na prova de conceito.

## ADR-005 — Aplicações dockerizadas e orquestradas por Docker Compose

**Contexto:** o ambiente envolve frontend, API, worker, PostgreSQL com PostGIS e Redis, e deve ser idêntico em todas as máquinas e na CI.

**Decisão:** todas as aplicações rodam em containers Docker, orquestrados por um único `docker-compose.yml` na raiz. Serviços: `frontend`, `api`, `worker` (mesma imagem da `api`, executando Sidekiq), `db` e `redis`. Configuração por variáveis de ambiente, com credenciais fora das imagens e do repositório; dados persistidos em volumes nomeados.

**Consequência:** `docker compose up` sobe o ambiente completo. Testes, lint e comandos do Rails rodam dentro dos containers. Novos serviços devem ser adicionados ao Compose, e não instalados diretamente no host.
