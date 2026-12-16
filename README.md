# RoutePack

Planejamento de rotas com capacidade de peso e volume. Veja a [arquitetura](arquitetura_routepack.md), as [regras do MVP](.ai/business-rules.md) e o [contrato OpenAPI](api/openapi.yml).

## Ambiente local

Pré-requisito: Docker com Compose e containers Linux. Em PowerShell:

```powershell
Copy-Item .env.example .env
docker compose up --build --wait
```

O frontend abre em `http://localhost:5173` e consome a API pelo proxy do Vite. A API fica disponível diretamente em `http://localhost:3000`; `GET /up` verifica a inicialização. O Compose de desenvolvimento publica as portas apenas no loopback.

O Compose mantém o arquivo de PID do Rails em um diretório temporário do contêiner da API, para que um encerramento abrupto não impeça a próxima inicialização.

Para criar a primeira empresa, defina `ROUTEPACK_ORGANIZATION`, `ROUTEPACK_ADMIN_EMAIL` e `ROUTEPACK_ADMIN_PASSWORD` no ambiente local e execute:

```powershell
docker compose run --rm -e ROUTEPACK_ORGANIZATION -e ROUTEPACK_ADMIN_EMAIL -e ROUTEPACK_ADMIN_PASSWORD api bundle exec rake routepack:bootstrap
Remove-Item Env:\ROUTEPACK_ADMIN_PASSWORD
```

Cadastre o endereço em **Administração → Dados da empresa → Endereço do depósito**. As novas rotas partem do depósito e retornam a ele; a otimização fica bloqueada até as coordenadas serem confirmadas. Cadastre os produtos, suas embalagens e a frota. Em **Pedidos**, informe o número, o endereço de entrega e os itens. Selecione o produto pelo nome e a embalagem desejada e informe o total em kg da linha. É possível adicionar outras embalagens do mesmo produto, mas cada peso precisa corresponder a embalagens inteiras.

Nos formulários de pedido e depósito, use **Consultar CEP** para preencher os dados disponíveis na BrasilAPI. Confira o endereço e informe número e complemento. A consulta é opcional: se falhar ou retornar dados incompletos, preencha manualmente. As coordenadas continuam sendo confirmadas separadamente, por geocodificação ou revisão manual.

Em **Planejamentos**, selecione os candidatos e execute uma otimização. O resultado aparece no histórico. Administradores e coordenadores podem aprovar versões; versões parciais exigem confirmação explícita. A expedição tem acesso apenas às versões aprovadas.

## Google Maps e SMTP

- Configure `GOOGLE_MAPS_SERVER_KEY` para Geocoding e Routes e `GOOGLE_CLOUD_PROJECT` para Route Optimization. Configure Application Default Credentials no backend: em desenvolvimento, use um override local do Compose para montar o arquivo de credenciais somente leitura em `api` e `worker` e aponte `GOOGLE_APPLICATION_CREDENTIALS` para o caminho **interno** desse arquivo. A identidade precisa de permissão `routeoptimization.locations.use`/acesso ao método `optimizeTours` no projeto.
- O mapa no browser usa `VITE_GOOGLE_MAPS_BROWSER_KEY`. Use outra chave, restrita ao domínio da aplicação e à Maps JavaScript API. Não use a chave do servidor no frontend.
- Para recuperação de senha, informe `ROUTEPACK_PUBLIC_URL` (URL pública do frontend), `ROUTEPACK_MAIL_FROM` e `SMTP_ADDRESS`. Ajuste `SMTP_PORT`, `SMTP_USERNAME` e `SMTP_PASSWORD` se necessário.
- Não versione `.env`, credenciais de nuvem ou arquivos de override com segredos. A integração real com o Google requer a prova de conceito documentada, em particular para matriz esparsa, consolidação, desempates e termos de armazenamento. Use somente dados autorizados para essa validação.

Os limites iniciais são 90 s por execução, 20 s por chamada ao solver e até três tentativas (obrigatória, parcial e agrupada por destino quando aplicável). Configure-os com `ROUTEPACK_TOTAL_TIMEOUT_S`, `ROUTEPACK_SOLVER_TIMEOUT_S` e `ROUTEPACK_MAX_ATTEMPTS`. Há limites de proteção de 100 locais e 1.000 demandas por otimização. Enquanto não houver política para comparar atendimentos parciais de demandas distintas, o motor não troca o primeiro parcial válido por outro que atende um conjunto diferente de embalagens.

## Integrações de pedidos

**Arquivo:** importe um CSV UTF-8 ou XLSX com primeira linha `order_number,address_id,product_package_id,quantity,quantity_type`. Use `packages` para embalagens ou `units` para unidades. Endereço e embalagem devem existir na empresa; os IDs aparecem em **Pedidos** e nas embalagens em **Produtos**. Use o mesmo endereço nas linhas do mesmo pedido. Cada pedido é atômico: um item inválido rejeita todo o pedido, sem impedir outros pedidos do mesmo arquivo. Limites: 2 MB, 5.000 itens.

**Webhook:** crie a integração na área de administração. Envie `POST /api/v1/webhooks/orders` com `Authorization: Bearer <token>`. O webhook mantém o contrato com `address_id`, `product_package_id` e `package_quantity`, sem cadastrar o endereço por texto nem sobrescrever pedidos existentes. O token é exibido só na criação ou rotação. O formulário manual usa o contrato de pedidos com endereço embutido e `total_weight_kg`.

## Verificação

```powershell
docker compose --env-file .env.example run --rm -e RAILS_ENV=test api sh -c 'ruby bin/rails db:prepare && bundle exec rspec && ruby bin/rails zeitwerk:check'
docker compose --env-file .env.example run --rm --no-deps frontend sh -c 'npm ci && npm run build && npm run lint'
```

Os testes do motor não chamam o Google. O Rails usa o banco isolado `routepack_test` e o adaptador de fila de testes. O esquema é criado pelas migrações: o dump automático fica desativado para não versionar objetos das extensões pré-instaladas na imagem PostGIS.
