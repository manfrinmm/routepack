# Arquitetura proposta — RoutePack

## 1. Funcionalidades principais

| Módulo                      | Funcionalidades                                                                                                                                                          |
| --------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| **Autenticação e empresas** | Login, recuperação de senha, cadastro da empresa e do depósito padrão, usuários e permissões.                                                                            |
| **Dashboard**               | Pedidos pendentes, planejamentos em andamento, ocupação média da frota (peso e volume), quilômetros planejados, custo estimado e alertas.                                |
| **Pedidos**                 | Cadastro manual, importação XLSX/CSV, integração com ERP/TMS, filtros, seleção e consulta. Cada item informa produto, apresentação comercial e quantidade de embalagens. |
| **Endereços**               | Cadastro de endereços da empresa, geocodificação pela Google Geocoding API e revisão de pontos imprecisos. Cada pedido tem um único endereço de destino.                 |
| **Produtos e embalagens**   | Produtos e suas apresentações comerciais (embalagens), com peso e dimensões por unidade de embalagem, usados no cálculo de peso e volume agregados.                      |
| **Frota**                   | Cadastro de veículos, capacidade de peso, dimensões internas úteis (volume calculado), custo por quilômetro e situação cadastral (ativo/inativo).                        |
| **Planejamento**            | Seleção de pedidos e de veículos candidatos, validação dos dados, execução da otimização e versionamento dos resultados. O depósito padrão é a origem e o destino.       |
| **Otimização de rotas**     | Distribuição dos pedidos entre veículos, divisão por embalagens inteiras quando necessário, sequência de paradas, distância rodoviária, tempo estimado e custo variável. |
| **Expedição**               | Romaneio por veículo: sequência de paradas, pedidos e embalagens por parada e visualização da rota no mapa.                                                              |
| **Replanejamento**          | Ajuste manual da distribuição e da sequência e reotimização após alteração de pedidos ou da seleção de veículos, sempre gerando uma nova versão.                         |
| **Planos**                  | Salvar, comparar, aprovar, exportar e consultar versões anteriores.                                                                                                      |
| **Integrações**             | Importação e exportação de dados com ERP, TMS e outros sistemas.                                                                                                         |

> **Fora do escopo:** cubagem 3D, janelas de atendimento, gestão de disponibilidade e restrições operacionais da frota. A roteirização considera a capacidade de peso e volume, sem garantir o encaixe físico da carga.

## 2. Tipos de usuários e permissões

Para transformar esses perfis em permissões de sistema, recomenda-se utilizar controle de acesso baseado em papéis (RBAC).

| Funcionalidade                  | Administrador | Planejador | Coordenador | Expedição |
| ------------------------------- | :-----------: | :--------: | :---------: | :-------: |
| Gerenciar usuários              |     Total     |     —      |      —      |     —     |
| Configurar empresa e depósito   |     Total     |  Consulta  |  Consulta   |     —     |
| Gerenciar endereços             |     Total     |   Total    |  Consulta   | Consulta  |
| Gerenciar produtos e embalagens |     Total     |   Total    |  Consulta   | Consulta  |
| Gerenciar pedidos               |     Total     |   Total    |  Consulta   | Consulta  |
| Gerenciar frota                 |     Total     |  Consulta  |    Total    | Consulta  |
| Criar planejamentos             |     Total     |   Total    |    Total    |     —     |
| Otimizar rotas                  |     Total     |   Total    |    Total    |     —     |
| Ajustar planejamento            |     Total     |   Total    |    Total    |     —     |
| Aprovar versões                 |     Total     |    Não     |    Total    |     —     |
| Visualizar versão aprovada      |     Total     |   Total    |    Total    |   Total   |
| Consultar romaneio              |     Total     |   Total    |    Total    |   Total   |
| Consultar indicadores           |     Total     |   Total    |    Total    |     —     |

## 3. Diagrama de arquitetura — camadas

Arquitetura em 3 camadas **Frontend + Backend API + Banco de dados**.

Isso permite começar com uma aplicação relativamente simples, mantendo os módulos organizados para evoluir posteriormente.

### 3.1. Visão macro da arquitetura

```mermaid
flowchart TB
    U[Usuários da plataforma]

    subgraph FE[CAMADA 1 — FRONTEND]
        R[React + TypeScript]
        UI[Dashboard, Pedidos, Endereços, Frota]
        PLAN[Planejador de rotas]
        MAP[Mapa de endereços e rotas]
        HTTP[Comunicação HTTP]
        R --> UI
        R --> PLAN
        R --> MAP
        UI --> HTTP
        PLAN --> HTTP
        MAP --> HTTP
    end

    subgraph BE[CAMADA 2 — BACKEND]
        AUTH[Autenticação e permissões]
        ORD[Pedidos, endereços e produtos]
        GEO[Geocodificação]
        FLEET[Gestão de frota]
        PLANNING[Planejamento e versões]
        ROUTING[Routing Engine]
        INT[Integrações]
        JOB[Processamento assíncrono]
    end

    subgraph GMP[GOOGLE MAPS PLATFORM]
        GGEO[Geocoding API]
        GROUTES[Routes API]
        GRO[Route Optimization API]
        GJS[Maps JavaScript API]
    end

    subgraph EXT[OUTROS SERVIÇOS]
        ERP[ERP / TMS]
        REDIS[Redis / Fila de tarefas]
    end

    subgraph DB[CAMADA 3 — DADOS]
        PG[(PostgreSQL + PostGIS)]
        FILES[(Arquivos de importação e exportação)]
    end

    U --> R
    MAP -.->|mapas e polylines| GJS
    HTTP -->|HTTPS / REST / JSON| AUTH
    AUTH --> ORD
    AUTH --> FLEET
    ORD --> GEO
    GEO --> GGEO
    ORD --> PLANNING
    FLEET --> PLANNING
    PLANNING --> JOB
    JOB <--> REDIS
    JOB --> ROUTING
    ROUTING -->|matriz de distâncias e tempos| GROUTES
    ROUTING -->|distribuição e sequência| GRO
    INT <--> ERP
    AUTH --> PG
    ORD --> PG
    FLEET --> PG
    PLANNING --> PG
    ROUTING --> PG
    INT --> PG
    ORD --> FILES
    JOB --> FILES
```

### 3.2. Responsabilidade de cada camada

| Camada            | Tecnologia           | Responsabilidade                                                                        |
| ----------------- | -------------------- | --------------------------------------------------------------------------------------- |
| Apresentação      | React + TypeScript   | Interface, formulários, tabelas e mapas de endereços e rotas.                           |
| Comunicação       | Axios ou Fetch       | Comunicação com a API REST.                                                             |
| Backend           | Ruby on Rails API    | Regras de negócio, autenticação, permissões, Routing Engine e integrações.              |
| Persistência      | PostgreSQL           | Usuários, endereços, pedidos, veículos, planejamentos, versões e snapshots.             |
| Geoespacial       | PostGIS              | Coordenadas e pontos geográficos.                                                       |
| Processamento     | Redis + Sidekiq      | Importações, geocodificação em lote, otimizações e exportações.                         |
| Serviços externos | Google Maps Platform | Geocodificação, matriz de distâncias e tempos, otimização de rotas e exibição de mapas. |

### 3.3. Containers e orquestração

Todas as aplicações rodam em containers Docker, e um único `docker-compose.yml` na raiz do repositório orquestra os serviços. Um `docker compose up` sobe o ambiente completo.

| Serviço    | Imagem                   | Responsabilidade                                                 |
| ---------- | ------------------------ | ---------------------------------------------------------------- |
| `frontend` | Dockerfile do React/Vite | Servidor de desenvolvimento ou build estático da interface.      |
| `api`      | Dockerfile do Rails      | API REST, regras de negócio e Routing Engine.                    |
| `worker`   | Mesma imagem da `api`    | Sidekiq: otimizações, importações, geocodificação e exportações. |
| `db`       | PostgreSQL com PostGIS   | Persistência e dados geoespaciais, com volume nomeado.           |
| `redis`    | Redis                    | Fila do Sidekiq, com volume nomeado.                             |

```mermaid
flowchart LR
    subgraph COMPOSE[docker compose]
        FRONT[frontend]
        API[api]
        WORKER[worker]
        DBS[(db — PostgreSQL + PostGIS)]
        RED[(redis)]
    end

    FRONT -->|HTTP /api/v1| API
    API --> DBS
    API --> RED
    WORKER --> RED
    WORKER --> DBS
    API -.->|HTTPS| GMP[Google Maps Platform]
    WORKER -.->|HTTPS| GMP
```

Diretrizes:

- Cada aplicação tem seu próprio `Dockerfile`. A `api` e o `worker` compartilham a mesma imagem, mudando apenas o comando de inicialização.
- Os serviços se comunicam pela rede interna do Compose, usando o nome do serviço como host (`db`, `redis`, `api`). Apenas `frontend` e `api` expõem portas ao host.
- A configuração vem de variáveis de ambiente. Chaves do Google e credenciais da service account ficam fora da imagem e do repositório (`.env` não versionado ou secrets do Compose); um `.env.example` documenta as variáveis.
- `db` e `redis` têm `healthcheck`, e `api` e `worker` usam `depends_on` com `condition: service_healthy`. As migrações rodam na inicialização da `api`, não no build da imagem.
- Dados do PostgreSQL e do Redis ficam em volumes nomeados. Em desenvolvimento, o código-fonte é montado como volume para recarga automática.
- Testes, lint e comandos do Rails rodam dentro dos containers (ex.: `docker compose run --rm api bundle exec rspec`), garantindo o mesmo ambiente em todas as máquinas e na CI.

## 4. Routing Engine (motor de roteirização)

O Routing Engine aplica as regras da [especificação funcional v1.0](./routepack-routing-engine.pdf) ao escopo simplificado do MVP:

- **Carga:** a capacidade é verificada por peso e volume agregados. Não há Packing Engine nem ciclo de redistribuição por rejeição física.
- **Destino:** a referência é o endereço do pedido. A consolidação ocorre por endereço dentro da rota de cada veículo.
- **Cálculos:** a Google Maps Platform fornece geocodificação, distâncias e tempos rodoviários e otimização da frota. O backend valida o resultado e calcula o custo e as ocupações.

### 4.1. Componentes

| Componente                  | Implementação                   | Responsabilidade                                                                                                                                         |
| --------------------------- | ------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Planejamento (Orchestrator) | Módulo `Planning` + job Sidekiq | Recupera depósito, pedidos e veículos candidatos; aciona o Routing Engine; aplica limites de tempo e tentativas; versiona o resultado e grava snapshots. |
| Routing Engine              | Serviço de domínio no Rails     | Valida dados, agrega peso e volume, decide a divisão de pedidos, monta o modelo do solver e pós-processa o resultado.                                    |
| `GeocodingProvider`         | Google Geocoding API            | Endereço → latitude, longitude, `place_id` e precisão da geocodificação.                                                                                 |
| `RoutingProvider`           | Google Routes API               | Matriz de distâncias e tempos (`computeRouteMatrix`) e geometria das rotas para o mapa (`computeRoutes`).                                                |
| `RouteSolver`               | Google Route Optimization API   | Distribuição dos pedidos entre veículos e sequência de paradas (`optimizeTours`).                                                                        |
| Fleet Management            | Módulo Frota                    | Fonte de verdade de capacidades, dimensões internas, custo/km e situação cadastral dos veículos.                                                         |

As interfaces separam as regras do RoutePack dos formatos das APIs do Google. O serviço de planejamento coordena as execuções sem duplicar as regras do motor.

### 4.2. Regras de negócio aplicadas

| Regra           | Resumo                                                           | Como é atendida                                                                                                                                    |
| --------------- | ---------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------- |
| RE-001          | Depósito padrão da empresa como origem e destino                 | Todas as rotas começam e terminam no endereço definido por `Organization.depot_address_id`.                                                        |
| RE-002          | Somente veículos candidatos selecionados                         | O usuário seleciona veículos ativos. O motor pode usar um subconjunto, mas nunca incluir outros veículos automaticamente.                          |
| RE-003          | No máximo uma viagem por veículo em cada planejamento            | Uma única rota por veículo utilizado, sem retorno intermediário ao depósito para recarga.                                                          |
| RE-004          | Apresentação comercial definida no pedido                        | `OrderItem` referencia um `ProductPackage` e informa `package_quantity`. O motor não altera a apresentação.                                        |
| RE-005          | Divisão somente quando nenhum veículo comporta o pedido integral | Testar a capacidade de cada candidato antes da distribuição (4.4). Só se permite dividir por embalagens inteiras, sem exceção por rejeição física. |
| RE-006          | Dimensões por apresentação                                       | Cada `ProductPackage` informa o peso e as dimensões de uma embalagem. O volume unitário é o produto das três dimensões.                            |
| RE-007          | Quantidade incompatível é rejeitada                              | `package_quantity` inteiro e maior que zero. Na importação por unidades, `quantidade % units_per_package ≠ 0` rejeita o item, sem arredondamento.  |
| RE-008          | Peso e volume são restrições obrigatórias                        | A soma das demandas (`loadDemands`) de cada rota deve respeitar simultaneamente os limites de peso e volume do veículo (`loadLimits`).             |
| RE-009          | Volume como filtro preliminar                                    | Volume agregado ≤ volume interno útil, sem percentual arbitrário de aproveitamento. Esse teste não comprova encaixe físico.                        |
| RE-010 / RE-011 | Planejamento parcial e capacidade insuficiente                   | Listar pedidos não alocados e motivos. O usuário pode rever a seleção e replanejar. Um resultado parcial nunca é exibido como completo.            |
| RE-012          | Minimizar o custo variável                                       | `costPerKilometer = cost_per_km` do veículo e `fixedCost = 0`.                                                                                     |
| RE-013          | Desempate por quantidade de veículos e distância                 | Comparador de tentativas (4.7).                                                                                                                    |
| RE-014          | Preferência por pedidos do mesmo endereço no mesmo veículo       | Preferir o mesmo veículo sem exceder capacidades. Na mesma rota, consolidar todos os pedidos do endereço em uma única parada (4.6).                |
| RE-015          | Distância rodoviária, nunca linha reta                           | Matriz da Routes API (`travelMode = DRIVE`) e `useGeodesicDistances = false`.                                                                      |
| RE-016          | Tempo padrão, sem trânsito em tempo real                         | `routingPreference = TRAFFIC_UNAWARE` na matriz e `considerRoadTraffic = false` no solver.                                                         |
| RE-017          | Tempo fora da função objetivo                                    | `costPerHour = 0` e `costPerTraveledHour = 0`; sem `timeWindows`, `routeDurationLimit` ou `breakRule`.                                             |
| RE-018          | Sem tempo de descarga                                            | `duration = "0s"` em cada visita; tempo total = soma dos deslocamentos.                                                                            |
| RE-019          | Informações do resultado                                         | Veículo, paradas em ordem, pedidos, apresentações e quantidades por parada, peso, volume, ocupações, distância, tempo e custo (4.6).               |
| RE-020 / RE-022 | Rejeição física e acessibilidade de descarga                     | Fora do MVP. As regras obrigatórias de capacidade e alocação continuam valendo antes da comparação de custos.                                      |
| RE-021          | Limites de tentativas e de tempo                                 | Aplicar limites configuráveis às execuções do motor (4.8), sem ciclo de validação física.                                                          |
| RE-023          | Provedor de rotas atrás de abstração                             | `RoutingProvider` e `GeocodingProvider` com adaptadores Google.                                                                                    |
| RE-024          | Solver de otimização                                             | `RouteSolver` usa a Google Route Optimization API. A prova de conceito validará a representação das regras do MVP (4.10).                          |
| RE-025          | Snapshots dos planejamentos                                      | Cada versão preserva entradas, alocações, sequência, distâncias, tempos, custos, provedor, solver, versões e parâmetros utilizados.                |
| RE-026          | Ajustes e reotimização geram nova versão                         | Cada ajuste manual ou reotimização cria uma nova `PlanningVersion` (4.9).                                                                          |

### 4.3. Fluxo de execução

1. **Preparar a versão:** registrar o depósito padrão, os pedidos e os veículos selecionados com os dados usados no cálculo.
2. **Validar as entradas:** exigir depósito geocodificado, veículos ativos com capacidades e custo/km, um endereço por pedido e embalagens com peso e dimensões. Rejeitar quantidades incompatíveis na origem, sem arredondamento.
3. **Calcular a demanda:** somar peso e volume de cada pedido e determinar quais pedidos admitem divisão (4.4).
4. **Montar a matriz:** usar o depósito e os endereços distintos por `address_id`. A Routes API calcula a distância e o tempo em cada sentido entre os pontos.
5. **Otimizar:** enviar as demandas, as capacidades, os custos por quilômetro e a matriz à Route Optimization API para distribuir os pedidos e sequenciar as visitas.
6. **Consolidar e validar:** agrupar por endereço em cada rota, verificar as alocações, recalcular os indicadores e identificar os pedidos não alocados com seus motivos.
7. **Comparar e salvar:** aplicar os critérios de desempate, registrar as tentativas e persistir o resultado da versão. Para o mapa, solicitar à Routes API o traçado na sequência final, sem reordenar as paradas.

### 4.4. Divisão de pedidos (RE-005)

```text
pesoPedidoKg   = Σ package_quantity × weight_kg
volumePedidoM3 = Σ package_quantity × (length_m × width_m × height_m)

cabeInteiro = existe veículo candidato v tal que
              pesoPedidoKg ≤ max_payload_kg(v) e volumePedidoM3 ≤ max_volume_m3(v)
```

- **Cabe inteiro:** enviar o pedido como uma única demanda indivisível. Se não houver espaço na solução, o pedido fica não alocado. Nem a economia de custo nem a falta de espaço residual autorizam a divisão.
- **Não cabe inteiro:** permitir a distribuição em mais de um veículo, sempre por embalagens inteiras da apresentação original. Nenhuma embalagem pode ser fracionada, duplicada ou substituída.
- **Embalagem que excede a capacidade de todos os candidatos:** indicar a impossibilidade de alocação e o motivo.

A divisão não cria pedidos comerciais. Para cada item, a soma das quantidades em `PackageAllocation` e das embalagens não alocadas deve ser igual à quantidade pedida.

**Exemplo:** 10 embalagens de 100 kg e 0,25 m³ totalizam 1.000 kg e 2,5 m³. Com dois candidatos de 600 kg e 2 m³ cada, é possível distribuir 6 e 4 embalagens. Se houver também um candidato de 1.000 kg e 2,5 m³, o pedido deve permanecer inteiro.

### 4.5. Integração com a Google Maps Platform

- **Geocoding API:** converte o endereço em coordenadas. O `place_id` auxilia na identificação de possíveis duplicidades, mas não substitui o `address_id`. Endereços com complementos distintos não devem ser unificados apenas por proximidade ou por compartilharem coordenadas.
- **Routes API:** `computeRouteMatrix` fornece metros e segundos por trecho rodoviário, sem trânsito em tempo real. `computeRoutes` fornece o traçado para exibição. Os limites por requisição devem ser tratados em lotes, sem impor limite de paradas por veículo.
- **Route Optimization API:** `optimizeTours` recebe a matriz, os veículos candidatos e as demandas (`shipments`). Cada demanda identifica o pedido ou as embalagens autorizadas para divisão e referencia o endereço correspondente na matriz. O backend confere os limites de peso e volume e a integridade dos pedidos antes de aceitar o resultado.
- **Maps JavaScript API:** exibe o depósito, os destinos e o traçado das rotas. Não calcula o custo nem altera a sequência.

### 4.6. Resultado e indicadores (RE-019)

Na rota de um veículo, todos os pedidos com o mesmo `address_id` formam uma única `RouteStop`, com um `StopOrder` por pedido e as respectivas apresentações e quantidades. Se dois veículos atenderem esse endereço, cada rota terá sua própria parada.

Os indicadores usam os trechos da **sequência final consolidada**, incluindo a saída do depósito e o retorno. Peso e volume transportados são as somas das embalagens efetivamente atribuídas ao veículo.

```text
volumeInternoM3(v)  = comprimentoInternoM × larguraInternaM × alturaInternaM
distanciaTotalKm(v) = Σ distanciaRodoviariaMetros(trecho) / 1000
tempoEstimadoMin(v) = Σ tempoDeslocamentoSegundos(trecho) / 60
custoRota(v)        = distanciaTotalKm(v) × custoPorKm(v)
custoTotal          = Σ custoRota(v), para os veículos utilizados
ocupacaoPeso(v)     = pesoTransportadoKg(v) / max_payload_kg(v) × 100
ocupacaoVolume(v)   = volumeTransportadoM3(v) / volumeInternoM3(v) × 100
```

**Exemplo:** dois pedidos para A e um para B no mesmo veículo geram duas paradas. Se os trechos depósito → A → B → depósito tiverem 12, 8 e 10 km, a distância será de 30 km. A R$ 3,85/km, o custo da rota será de **R$ 115,50**.

O resultado é `complete` quando todos os pedidos estão integralmente alocados, `partial` quando há alocação e pendências ou `infeasible` quando nenhum pedido pode ser alocado. Cada pendência informa o pedido, as embalagens não alocadas e o motivo.

Motivos de não alocação:

| Código                             | Origem                                                                                    |
| ---------------------------------- | ----------------------------------------------------------------------------------------- |
| `ADDRESS_NOT_GEOCODED`             | Validação: endereço sem coordenadas confiáveis.                                           |
| `INVALID_PACKAGE_DATA`             | Validação: embalagem sem peso ou dimensões.                                               |
| `PACKAGE_EXCEEDS_VEHICLE_CAPACITY` | Divisão: uma embalagem excede o peso ou o volume de todos os veículos candidatos.         |
| `ROUTE_NOT_FOUND`                  | Matriz: sem rota rodoviária entre o depósito e o destino (`condition = ROUTE_NOT_FOUND`). |
| `INSUFFICIENT_FLEET_CAPACITY`      | Capacidade insuficiente de peso ou volume comprovada na frota selecionada.                |
| `NOT_ASSIGNED_BY_SOLVER`           | Demanda não alocada pelo otimizador sem causa específica comprovada.                      |

### 4.7. Hierarquia de avaliação e desempate

O motor descarta alternativas que violem as regras obrigatórias. Busca atender todos os pedidos e não troca uma solução completa por uma parcial apenas para reduzir o custo. Para cenários com atendimento equivalente, compara:

1. Menor custo variável total.
2. Em caso de custos equivalentes, menor quantidade de veículos utilizados.
3. Persistindo o empate, menor distância rodoviária total.

O número de veículos é apenas um desempate. Não se adiciona custo fixo, custo de tempo ou de descarga. Eventuais penalidades técnicas do solver por demandas não alocadas não entram no custo operacional informado.

### 4.8. Falhas e limites (RE-021)

- **Geocodificação:** pontos imprecisos exigem revisão. Sem depósito válido, não se inicia o cálculo. Um destino sem coordenadas confiáveis impede a alocação dos pedidos daquele endereço.
- **Matriz:** não usar trechos sem rota rodoviária nem substituí-los por linha reta. Se não houver percurso válido de ida e volta para um destino, informar o motivo nos pedidos afetados.
- **Execução:** limitar o tempo total de processamento e o número de tentativas. Registrar cada tentativa e seu diagnóstico. Se houver resultado válido, informar o grau de atendimento. Falha técnica sem resultado gera `failed`, não `infeasible` nem custo zero.

### 4.9. Ajustes manuais e reotimização (RE-026)

- **Ajuste manual:** mover pedidos inteiros, redistribuir embalagens inteiras nos casos permitidos por RE-005 ou reordenar paradas. O backend revalida as regras obrigatórias, consolida os endereços por rota e recalcula as métricas antes de criar a versão (`source = manual`).
- **Reotimização:** executar novamente o motor a partir de uma versão ou após alterar a seleção de pedidos e veículos. Reavaliar a possibilidade de divisão com os candidatos da nova versão (`source = optimization`).
- Versões anteriores são imutáveis e continuam consultáveis.

### 4.10. Pendências para a prova de conceito

- Validar a integração da matriz com o otimizador, a indivisibilidade das embalagens, a divisão condicionada, o agrupamento por endereço e o tratamento de `skippedShipments` em planos parciais. A alternativa OR-Tools citada em RE-024 só será avaliada se o solver do Google não atender às regras.
- Definir a normalização e a identificação de endereços equivalentes na importação, antes de atribuir o `address_id`.
- Definir a tolerância para custos equivalentes, a comparação de cenários parciais com pedidos distintos, os limites de execução e a política de novas tentativas.
- Validar as condições de armazenamento dos dados da Google Maps Platform nos snapshots (RE-025).

## 5. Entidades principais e relacionamentos

A empresa cadastra endereços e define um deles como depósito padrão. Cada pedido aponta diretamente para **um endereço de destino** da mesma empresa. Vários pedidos podem compartilhar esse endereço. O planejamento distribui as embalagens entre os veículos selecionados e registra as rotas por versão.

### 5.1. Entidades propostas

| Entidade            | Responsabilidade                                      | Principais atributos                                                                                                                                                                           |
| ------------------- | ----------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `Organization`      | Empresa contratante do SaaS                           | id, name, document, depot_address_id                                                                                                                                                           |
| `User`              | Usuário da plataforma                                 | id, name, email, password                                                                                                                                                                      |
| `Membership`        | Vínculo do usuário com empresa e papel                | user_id, organization_id, role                                                                                                                                                                 |
| `Address`           | Endereço de destino ou do depósito                    | id, organization_id, street, number, complement, district, city, state, zip_code, formatted_address, latitude, longitude, place_id, location_type, geocoding_status                            |
| `Product`           | Cadastro dos produtos transportados                   | name, sku                                                                                                                                                                                      |
| `ProductPackage`    | Apresentação comercial (embalagem) do produto         | product_id, name, units_per_package, weight_kg, length_m, width_m, height_m, volume_m3                                                                                                         |
| `Order`             | Pedido com um único endereço de destino               | id, organization_id, order_number, address_id, status                                                                                                                                          |
| `OrderItem`         | Itens pertencentes ao pedido                          | order_id, product_package_id, package_quantity                                                                                                                                                 |
| `Vehicle`           | Cadastro da frota                                     | plate, type, max_payload_kg, internal_length_m, internal_width_m, internal_height_m, max_volume_m3, cost_per_km, active                                                                        |
| `Planning`          | Planejamento e seleção atual de pedidos e veículos    | organization_id, name, planning_date, status, created_by_id                                                                                                                                    |
| `PlanningVehicle`   | Veículos candidatos da versão e seus snapshots        | planning_version_id, vehicle_id, snapshot (capacidades, dimensões e custo/km)                                                                                                                  |
| `PlanningOrder`     | Pedidos da versão e seus snapshots                    | planning_version_id, order_id, snapshot (endereço, coordenadas, itens, apresentações, quantidades, dimensões, pesos e volumes)                                                                 |
| `DistanceMatrix`    | Matriz de distâncias e tempos usada na otimização     | planning_id, provider, travel_mode, routing_preference, location_keys, distances_m, durations_s, computed_at                                                                                   |
| `PlanningVersion`   | Versão do resultado (otimização ou ajuste manual)     | planning_id, number, source, status, depot_snapshot, distance_matrix_id, total_cost, total_distance_km, total_travel_time_min, vehicles_used, approved_at, approved_by_id                      |
| `PlanningAttempt`   | Execuções do solver que geraram a versão              | planning_version_id, solver, solver_version, parameters, request_payload, response_payload, status, duration_ms, error                                                                         |
| `Route`             | Rota de um veículo na versão                          | planning_version_id, planning_vehicle_id, total_weight_kg, total_volume_m3, total_distance_km, estimated_travel_time_min, estimated_cost, weight_occupancy_pct, volume_occupancy_pct, polyline |
| `RouteStop`         | Parada única por endereço na rota                     | route_id, sequence, address_id, address_snapshot, distance_from_previous_km, travel_time_from_previous_min                                                                                     |
| `StopOrder`         | Pedidos atendidos em cada parada                      | route_stop_id, planning_order_id                                                                                                                                                               |
| `PackageAllocation` | Embalagens de cada item atribuídas a cada parada/rota | stop_order_id, order_item_id, package_quantity                                                                                                                                                 |
| `UnallocatedOrder`  | Pedidos (ou parte deles) não alocados na versão       | planning_version_id, planning_order_id, reason_code, reason, unallocated_packages                                                                                                              |
| `Integration`       | Configuração de integração externa                    | provider, type, configuration                                                                                                                                                                  |
| `ImportBatch`       | Controle de importações                               | filename, status, total_records, errors                                                                                                                                                        |

Observações:

- `Organization.depot_address_id` e `Order.address_id` referenciam `Address.id`. O primeiro identifica o depósito padrão (RE-001); o segundo é obrigatório para cada pedido.
- O par `(route_id, address_id)` é único em `RouteStop`. `StopOrder` preserva os pedidos de cada parada, mesmo quando outros veículos visitam o mesmo endereço (RE-014).
- `ProductPackage.volume_m3` e `Vehicle.max_volume_m3` são calculados a partir das dimensões (RE-006 e RE-008).
- `Vehicle.active` indica apenas a situação cadastral. A seleção dos veículos candidatos é manual (RE-002).
- `PlanningVersion.status`: `processing`, `complete`, `partial`, `infeasible` ou `failed`. `source`: `optimization` ou `manual`.
- A seleção atual pode mudar. Cada versão preserva o depósito e as coordenadas, os pedidos e os veículos usados naquela execução. Alterações cadastrais ou de seleção não modificam o histórico (RE-025).

### 5.2. Diagrama entidade-relacionamento

```mermaid
erDiagram
    ORGANIZATION ||--o{ MEMBERSHIP : possui
    USER ||--o{ MEMBERSHIP : participa

    ORGANIZATION ||--o{ ADDRESS : cadastra
    ORGANIZATION |o--|| ADDRESS : deposito_padrao
    ORGANIZATION ||--o{ PRODUCT : cadastra
    PRODUCT ||--|{ PRODUCT_PACKAGE : apresenta
    ORGANIZATION ||--o{ VEHICLE : possui
    ORGANIZATION ||--o{ ORDER : recebe

    ADDRESS ||--o{ ORDER : destino_de
    ORDER ||--|{ ORDER_ITEM : contem
    PRODUCT_PACKAGE ||--o{ ORDER_ITEM : define

    ORGANIZATION ||--o{ PLANNING : cria
    USER ||--o{ PLANNING : planeja
    PLANNING }o--o{ ORDER : seleciona
    PLANNING }o--o{ VEHICLE : seleciona
    PLANNING ||--o{ DISTANCE_MATRIX : calcula
    PLANNING ||--o{ PLANNING_VERSION : versiona
    PLANNING_VERSION ||--|{ PLANNING_ORDER : inclui
    ORDER ||--o{ PLANNING_ORDER : participa
    PLANNING_VERSION ||--|{ PLANNING_VEHICLE : inclui
    VEHICLE ||--o{ PLANNING_VEHICLE : candidato
    DISTANCE_MATRIX |o--o{ PLANNING_VERSION : utilizada_em
    PLANNING_VERSION ||--o{ PLANNING_ATTEMPT : executa

    PLANNING_VERSION ||--o{ ROUTE : gera
    PLANNING_VEHICLE ||--o{ ROUTE : atende
    ROUTE ||--|{ ROUTE_STOP : possui
    ADDRESS ||--o{ ROUTE_STOP : localiza
    ROUTE_STOP ||--|{ STOP_ORDER : atende
    PLANNING_ORDER ||--o{ STOP_ORDER : entregue_em
    STOP_ORDER ||--|{ PACKAGE_ALLOCATION : carrega
    ORDER_ITEM ||--o{ PACKAGE_ALLOCATION : aloca

    PLANNING_VERSION ||--o{ UNALLOCATED_ORDER : lista
    PLANNING_ORDER ||--o{ UNALLOCATED_ORDER : nao_alocado

    ORGANIZATION ||--o{ INTEGRATION : configura
    ORGANIZATION ||--o{ IMPORT_BATCH : importa
```

## 6. Endpoints da API REST

A API será responsável por centralizar as regras de negócio e disponibilizar os dados para o React.

Todas as rotas com o prefixo: `/api/v1`

### 6.1. Autenticação e usuários

| Método | Endpoint       | Descrição                     |
| ------ | -------------- | ----------------------------- |
| POST   | `/auth/login`  | Realizar login                |
| DELETE | `/auth/logout` | Encerrar sessão               |
| GET    | `/auth/me`     | Consultar usuário autenticado |
| GET    | `/users`       | Listar usuários               |
| POST   | `/users`       | Cadastrar usuário             |
| PATCH  | `/users/:id`   | Atualizar usuário             |
| DELETE | `/users/:id`   | Desativar usuário             |

### 6.2. Empresa e depósito

| Método | Endpoint              | Descrição                                             |
| ------ | --------------------- | ----------------------------------------------------- |
| GET    | `/organization`       | Consultar dados da empresa                            |
| PATCH  | `/organization`       | Atualizar dados da empresa                            |
| GET    | `/organization/depot` | Consultar o depósito padrão                           |
| PUT    | `/organization/depot` | Definir o endereço do depósito padrão (geocodificado) |

### 6.3. Endereços e produtos

| Método | Endpoint                 | Descrição                                                 |
| ------ | ------------------------ | --------------------------------------------------------- |
| GET    | `/addresses`             | Listar ou pesquisar endereços da empresa                  |
| POST   | `/addresses`             | Cadastrar endereço e solicitar geocodificação             |
| GET    | `/addresses/:id`         | Consultar endereço e situação da geocodificação           |
| PATCH  | `/addresses/:id`         | Atualizar endereço ou confirmar coordenadas no mapa       |
| POST   | `/addresses/:id/geocode` | Reprocessar geocodificação                                |
| GET    | `/products`              | Listar produtos                                           |
| POST   | `/products`              | Cadastrar produto                                         |
| GET    | `/products/:id`          | Consultar produto                                         |
| PATCH  | `/products/:id`          | Atualizar produto                                         |
| GET    | `/products/:id/packages` | Listar apresentações comerciais (embalagens)              |
| POST   | `/products/:id/packages` | Cadastrar apresentação com peso e dimensões por embalagem |
| PATCH  | `/product-packages/:id`  | Atualizar apresentação                                    |

### 6.4. Pedidos

Cada pedido deve manter um único `address_id` da empresa. Importações e integrações devem identificar ou cadastrar o endereço antes de associá-lo ao pedido. Correspondências ambíguas exigem revisão.

| Método | Endpoint          | Descrição                                                                    |
| ------ | ----------------- | ---------------------------------------------------------------------------- |
| GET    | `/orders`         | Listar pedidos                                                               |
| POST   | `/orders`         | Cadastrar pedido com endereço de destino e itens                             |
| GET    | `/orders/:id`     | Consultar pedido                                                             |
| PATCH  | `/orders/:id`     | Atualizar pedido                                                             |
| DELETE | `/orders/:id`     | Cancelar pedido                                                              |
| POST   | `/orders/imports` | Importar pedidos via XLSX/CSV (rejeita quantidades fracionadas de embalagem) |
| GET    | `/imports/:id`    | Consultar resultado da importação                                            |

### 6.5. Frota

| Método | Endpoint        | Descrição                               |
| ------ | --------------- | --------------------------------------- |
| GET    | `/vehicles`     | Listar veículos (filtro por ativo)      |
| POST   | `/vehicles`     | Cadastrar veículo                       |
| GET    | `/vehicles/:id` | Consultar veículo                       |
| PATCH  | `/vehicles/:id` | Atualizar veículo ou situação cadastral |

Os dados do veículo precisam contemplar:

- Placa e tipo de veículo.
- Capacidade máxima de peso (kg).
- Comprimento, largura e altura internos úteis (m).
- Volume máximo, calculado: `max_volume_m3 = internal_length_m × internal_width_m × internal_height_m` (RE-008).
- Custo por quilômetro (RE-012).
- Situação cadastral (ativo/inativo): veículos inativos não podem participar de novos planejamentos (RE-002).

### 6.6. Planejamento e versões

Alterações na seleção de pedidos ou veículos valem para a próxima execução, sem modificar as versões já calculadas.

| Método | Endpoint                                    | Descrição                                                                                |
| ------ | ------------------------------------------- | ---------------------------------------------------------------------------------------- |
| GET    | `/plannings`                                | Listar planejamentos                                                                     |
| POST   | `/plannings`                                | Criar planejamento (usa o depósito padrão da empresa)                                    |
| GET    | `/plannings/:id`                            | Consultar planejamento                                                                   |
| PATCH  | `/plannings/:id`                            | Atualizar planejamento                                                                   |
| POST   | `/plannings/:id/orders`                     | Adicionar pedidos                                                                        |
| DELETE | `/plannings/:id/orders/:order_id`           | Remover pedido                                                                           |
| POST   | `/plannings/:id/vehicles`                   | Selecionar veículos candidatos (somente ativos)                                          |
| DELETE | `/plannings/:id/vehicles/:vehicle_id`       | Remover veículo candidato                                                                |
| POST   | `/plannings/:id/validate`                   | Validar endereços, embalagens, peso e volume sem otimizar                                |
| POST   | `/plannings/:id/optimize`                   | Executar otimização em background; retorna `202` com a nova versão (`processing`)        |
| GET    | `/plannings/:id/versions`                   | Listar versões                                                                           |
| GET    | `/planning-versions/:id`                    | Consultar versão: status, totais, rotas e pedidos não alocados                           |
| GET    | `/planning-versions/:id/routes`             | Consultar rotas, paradas, pedidos e embalagens por parada                                |
| GET    | `/planning-versions/:id/unallocated-orders` | Consultar pedidos não alocados e motivos                                                 |
| POST   | `/planning-versions/:id/adjustments`        | Ajuste manual de distribuição e sequência (gera nova versão)                             |
| POST   | `/planning-versions/:id/reoptimize`         | Reotimizar a partir da versão (gera nova versão)                                         |
| POST   | `/planning-versions/:id/approve`            | Aprovar versão (versões parciais exigem confirmação explícita e continuam como parciais) |
| POST   | `/planning-versions/:id/export`             | Exportar versão e romaneio                                                               |

### 6.7. Dashboard

| Método | Endpoint                     | Descrição                                                             |
| ------ | ---------------------------- | --------------------------------------------------------------------- |
| GET    | `/dashboard/summary`         | Indicadores gerais                                                    |
| GET    | `/dashboard/alerts`          | Alertas operacionais (endereços a revisar, pedidos não alocados etc.) |
| GET    | `/dashboard/fleet-occupancy` | Ocupação média da frota por peso e volume                             |
| GET    | `/dashboard/recent-plans`    | Últimos planejamentos                                                 |

### 6.8. Integrações

| Método | Endpoint                 | Descrição                            |
| ------ | ------------------------ | ------------------------------------ |
| GET    | `/integrations`          | Listar integrações                   |
| POST   | `/integrations`          | Configurar integração                |
| PATCH  | `/integrations/:id`      | Atualizar integração                 |
| POST   | `/integrations/:id/test` | Testar conexão                       |
| POST   | `/webhooks/orders`       | Receber pedidos de sistemas externos |

## 7. Tecnologias sugeridas

Considerando as tecnologias definidas para o projeto, esta seria a recomendação:

| Camada              | Tecnologia                                               | Utilização                                                                           |
| ------------------- | -------------------------------------------------------- | ------------------------------------------------------------------------------------ |
| Frontend            | **React + TypeScript**                                   | Desenvolvimento da aplicação web.                                                    |
| Build               | Vite                                                     | Ambiente de desenvolvimento e build.                                                 |
| Rotas frontend      | React Router                                             | Navegação entre módulos.                                                             |
| Requisições         | Axios + TanStack Query                                   | Comunicação e gerenciamento de dados da API.                                         |
| Formulários         | React Hook Form + Zod                                    | Formulários e validação.                                                             |
| Interface           | shadcn/ui + Tailwind CSS                                 | Componentes e identidade visual.                                                     |
| Mapas               | Google Maps JavaScript API (`@vis.gl/react-google-maps`) | Exibição de endereços, depósito e rotas (polylines).                                 |
| Backend             | **Ruby on Rails (API)**                                  | Regras de negócio, Routing Engine e endpoints REST.                                  |
| ORM                 | Active Record                                            | Mapeamento objeto-relacional.                                                        |
| Autenticação        | Devise                                                   | Autenticação dos usuários.                                                           |
| Autorização         | Pundit                                                   | Controle de permissões.                                                              |
| Banco               | **PostgreSQL**                                           | Persistência dos dados.                                                              |
| Geoespacial         | PostGIS                                                  | Coordenadas e pontos geográficos.                                                    |
| Filas               | Redis + Sidekiq                                          | Processamentos demorados.                                                            |
| Geocodificação      | Google Geocoding API                                     | Conversão de endereços em coordenadas e `place_id`.                                  |
| Distâncias e tempos | Google Routes API                                        | Matriz de distância rodoviária e tempo (`computeRouteMatrix`) e geometria das rotas. |
| Otimização          | Google Route Optimization API                            | Alocação de pedidos, seleção de veículos e sequência de paradas.                     |
| Integração HTTP     | Faraday + googleauth                                     | Chamadas às APIs do Google e autenticação por service account.                       |
| Testes              | RSpec                                                    | Testes do backend.                                                                   |
| Documentação        | OpenAPI / Swagger                                        | Documentação dos endpoints.                                                          |
| Containers          | **Docker + Docker Compose**                              | Empacotamento de todas as aplicações e orquestração do ambiente (3.3).               |

## 8. Fluxos principais do sistema

### 8.1. Fluxo de criação de planejamento

```mermaid
flowchart TD
    A([Início]) --> B[Importar ou consultar pedidos]
    B --> C[Selecionar pedidos pendentes]
    C --> D[Selecionar veículos candidatos ativos]
    D --> E[Validar depósito, endereço de cada pedido, embalagens, peso e volume]
    E --> F{Pode iniciar o cálculo?}

    F -->|Não| G[Corrigir dados obrigatórios na origem]
    G --> E

    F -->|Sim| H[Agregar peso e volume por pedido]
    H --> I[Definir divisão por embalagens inteiras — RE-005]
    I --> J[Obter matriz de distâncias e tempos — Routes API]
    J --> K[Otimizar distribuição e sequência — Route Optimization API]
    K --> L[Consolidar por endereço em cada rota e calcular indicadores e pendências]
    L --> M[Salvar nova versão com snapshots]
    M --> N{Resultado}

    N -->|Inviável| V[Exibir motivos e rever seleção]
    V --> C
    N -->|Parcial| O[Exibir pedidos não alocados e motivos]
    O --> P[Apresentar versão ao planejador]
    N -->|Completo| P

    P --> Q{Decisão}
    Q -->|Alterar seleção| C
    Q -->|Ajustar manualmente| R[Revalidar alocações, consolidar paradas e recalcular métricas]
    R --> M
    Q -->|Reotimizar| E
    Q -->|Aprovar| S[Aprovar versão]
    S --> T[Gerar romaneio para expedição]
    T --> U([Fim])
```

Uma versão parcial exige confirmação explícita para aprovação e mantém as pendências visíveis. O romaneio de cada veículo lista apenas as embalagens alocadas, agrupadas por parada e pedido.

### 8.2. Sequência da otimização

```mermaid
sequenceDiagram
    actor P as Planejador
    participant FE as Frontend
    participant API as Rails API
    participant Q as Sidekiq
    participant RE as Routing Engine
    participant RT as Google Routes API
    participant RO as Google Route Optimization API
    participant DB as PostgreSQL

    P->>FE: Otimizar planejamento
    FE->>API: POST /plannings/:id/optimize
    API->>DB: Cria PlanningVersion (processing) e snapshots
    API->>Q: Enfileira OptimizePlanningJob
    API-->>FE: 202 Accepted (version_id)
    Q->>RE: Executa otimização
    RE->>RE: Valida, agrega peso e volume e define divisões
    RE->>RT: computeRouteMatrix (DRIVE, TRAFFIC_UNAWARE)
    RT-->>RE: Distâncias e tempos
    RE->>RO: optimizeTours (matriz injetada, timeout)
    RO-->>RE: routes e skippedShipments
    RE->>RE: Consolida por endereço em cada rota e valida alocações e indicadores
    RE->>DB: Persiste rotas, alocações, não alocados e status
    opt Há rotas para exibir
        RE->>RT: computeRoutes na sequência final
        RT-->>RE: Traçado por rota
        RE->>DB: Registra traçado
    end
    FE->>API: GET /planning-versions/:id (polling)
    API-->>FE: processing, complete, partial, infeasible ou failed
```
