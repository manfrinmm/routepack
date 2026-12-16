# Regras de negócio — RoutePack

Resumo do MVP conforme a [arquitetura proposta](../arquitetura_routepack.md) e a [especificação funcional do Routing Engine](../routepack-routing-engine.pdf). Onde a especificação descreve integração com o Packing Engine, vale o escopo simplificado da arquitetura.

## Depósito, destinos e frota — RE-001 a RE-003, RE-014

- Cada empresa pode cadastrar um depósito padrão em Administração. Todas as novas rotas saem dele e retornam a ele. Um depósito novo ou alterado pode ser salvo pendente; sem coordenadas confirmadas, não iniciar novos cálculos. Versões históricas conservam o depósito do seu snapshot.
- Cada pedido aponta para um único `address_id` da mesma empresa. Destinos sem coordenadas confiáveis ficam pendentes; endereços imprecisos exigem revisão.
- O usuário seleciona os veículos candidatos ativos. O motor pode usar um subconjunto, mas não incluir outros veículos. Cada veículo utilizado faz no máximo uma viagem por planejamento, sem retorno intermediário para recarga.
- Prefira alocar pedidos do mesmo endereço no mesmo veículo sem violar as restrições obrigatórias. Dentro de cada rota, agrupe todos os pedidos com o mesmo `address_id` em uma única parada.

## Embalagens e capacidade — RE-004 a RE-009

- Cada item define sua embalagem e uma quantidade inteira positiva. No pedido manual, um mesmo produto pode aparecer em várias embalagens. O peso total de cada linha deve ser múltiplo exato de `weight_kg`; rejeite sem arredondar. Se a quantidade importada em unidades não for múltipla de `units_per_package`, rejeite também.
- Some peso e volume por embalagem multiplicados pela quantidade. O volume unitário e o volume interno útil do veículo são calculados por comprimento × largura × altura. Cada rota respeita os dois limites simultaneamente, sem fator arbitrário de aproveitamento.
- Se pelo menos um veículo candidato comportar o pedido inteiro em peso **e** volume, trate-o como indivisível, mesmo que não sobre capacidade após alocar outros pedidos.
- Se nenhum candidato comportar o pedido inteiro, permita distribuir embalagens inteiras sem alterar a apresentação. Por item, a quantidade alocada mais a não alocada deve corresponder exatamente à quantidade pedida.
- Peso e volume agregados não garantem encaixe físico. Cubagem 3D, rejeição física e acessibilidade de descarga (RE-020 e RE-022) não fazem parte do MVP.

## Otimização e indicadores — RE-012 a RE-019, RE-021

- Respeite as restrições obrigatórias antes de comparar custos. Não troque um plano completo por um parcial só para reduzir custo. Para atendimento equivalente, minimize o custo variável total; em custos equivalentes, prefira menos veículos e depois menor distância total.
- Custo da rota = distância rodoviária em km × custo/km do veículo. Custo total = soma dos custos das rotas. Não inclua custo fixo, penalidades técnicas do solver ou tempo na métrica financeira.
- Calcule distância e tempo sobre os trechos da sequência consolidada, incluindo ida e retorno ao depósito. Nunca use distância em linha reta. Tempo de viagem é informativo, sem trânsito em tempo real, janelas de atendimento ou tempo de descarga.
- Informe veículo, paradas em ordem, pedidos e embalagens por parada, peso, volume, ocupações, distância, tempo e custo. Limite o tempo de processamento e o número de tentativas.

## Resultados e versões — RE-010, RE-011, RE-025, RE-026

- `complete`: toda a demanda foi alocada. `partial`: há alocação e pendências. `infeasible`: o cálculo não encontrou alocação possível. `failed`: falha técnica sem resultado válido. Uma versão parcial nunca é apresentada como completa.
- Liste pedidos ou embalagens não alocados e seus motivos. Não atribua automaticamente falta de capacidade a uma demanda que o solver deixou sem alocação.
- Ajustes manuais revalidam as mesmas regras obrigatórias e recalculam as métricas. Ajuste ou reotimização cria uma nova versão com os dados usados na execução; alterações de cadastro ou seleção não modificam o histórico.
- Uma versão parcial só pode ser aprovada com confirmação explícita. O romaneio lista apenas as embalagens alocadas.

## Pontos ainda em aberto

Normalização de endereços equivalentes na importação, tolerância de custos equivalentes, comparação entre planos parciais com demandas distintas e valores iniciais dos limites de execução e retentativa.
