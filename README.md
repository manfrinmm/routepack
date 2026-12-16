# RoutePack

Planejamento de rotas com capacidade de peso e volume. Veja a [arquitetura](arquitetura_routepack.md), as [regras do MVP](.ai/business-rules.md) e o [contrato OpenAPI](api/openapi.yml).

## Ambiente local

Pré-requisito: Docker com Compose e containers Linux. Em PowerShell:

```powershell
Copy-Item .env.example .env
docker compose up --build --wait
```

O frontend abre em `http://localhost:5173` e consome a API pelo proxy do Vite. A API fica disponível diretamente em `http://localhost:3000`; `GET /up` verifica a inicialização. O Compose de desenvolvimento publica as portas apenas no loopback.

Para criar a primeira empresa, defina `ROUTEPACK_ORGANIZATION`, `ROUTEPACK_ADMIN_EMAIL` e `ROUTEPACK_ADMIN_PASSWORD` no ambiente local e execute:

```powershell
docker compose run --rm -e ROUTEPACK_ORGANIZATION -e ROUTEPACK_ADMIN_EMAIL -e ROUTEPACK_ADMIN_PASSWORD api bundle exec rake routepack:bootstrap
Remove-Item Env:\ROUTEPACK_ADMIN_PASSWORD
```

Cadastre e confirme o endereço do depósito em **Endereços** e marque-o como padrão. Cadastre produtos, apresentações, veículos e pedidos. Em **Planejamentos**, selecione os candidatos e execute uma otimização. O resultado aparece no histórico. Administradores e coordenadores podem aprovar versões; versões parciais exigem confirmação explícita. A expedição tem acesso apenas às versões aprovadas.

## Google Maps e SMTP

- Configure `GOOGLE_MAPS_SERVER_KEY` para Geocoding e Routes e `GOOGLE_CLOUD_PROJECT` para Route Optimization. Configure Application Default Credentials no backend: em desenvolvimento, use um override local do Compose para montar o arquivo de credenciais somente leitura em `api` e `worker` e aponte `GOOGLE_APPLICATION_CREDENTIALS` para o caminho **interno** desse arquivo. A identidade precisa de permissão `routeoptimization.locations.use`/acesso ao método `optimizeTours` no projeto.
- O mapa no browser usa `VITE_GOOGLE_MAPS_BROWSER_KEY`. Use outra chave, restrita ao domínio da aplicação e à Maps JavaScript API. Não use a chave do servidor no frontend.
- Para recuperação de senha, informe `ROUTEPACK_PUBLIC_URL` (URL pública do frontend), `ROUTEPACK_MAIL_FROM` e `SMTP_ADDRESS`. Ajuste `SMTP_PORT`, `SMTP_USERNAME` e `SMTP_PASSWORD` se necessário.
- Não versione `.env`, credenciais de nuvem ou arquivos de override com segredos. A integração real com o Google requer a prova de conceito documentada, em particular para matriz esparsa, consolidação, desempates e termos de armazenamento. Use somente dados autorizados para essa validação.

Os limites iniciais são 90 s por execução, 20 s por chamada ao solver e até três tentativas (obrigatória, parcial e agrupada por destino quando aplicável). Configure-os com `ROUTEPACK_TOTAL_TIMEOUT_S`, `ROUTEPACK_SOLVER_TIMEOUT_S` e `ROUTEPACK_MAX_ATTEMPTS`. Há limites de proteção de 100 locais e 1.000 demandas por otimização. Enquanto não houver política para comparar atendimentos parciais de demandas distintas, o motor não troca o primeiro parcial válido por outro que atende um conjunto diferente de embalagens.

## Integrações de pedidos

**Arquivo:** importe um CSV UTF-8 ou XLSX com primeira linha `order_number,address_id,product_package_id,quantity,quantity_type`. Use `packages` para embalagens ou `units` para unidades. Endereço e apresentação devem existir na empresa; use o mesmo endereço nas linhas do mesmo pedido. Cada pedido é atômico: um item inválido rejeita todo o pedido, sem impedir outros pedidos do mesmo arquivo. Limites: 2 MB, 5.000 itens.

**Webhook:** crie a integração na área de administração. Envie `POST /api/v1/webhooks/orders` com `Authorization: Bearer <token>` e o mesmo JSON da criação manual de pedido. O token é exibido só na criação ou rotação. A API não identifica endereços por texto nem sobrescreve pedidos existentes, e não inclui conectores específicos de fornecedores.

## Verificação

```powershell
docker compose --env-file .env.example run --rm -e RAILS_ENV=test api sh -c 'ruby bin/rails db:prepare && bundle exec rspec && ruby bin/rails zeitwerk:check'
docker compose --env-file .env.example run --rm --no-deps frontend sh -c 'npm ci && npm run build && npm run lint'
```

Os testes do motor não chamam o Google. O Rails usa o banco isolado `routepack_test` e o adaptador de fila de testes. O esquema é criado pelas migrações: o dump automático fica desativado para não versionar objetos das extensões pré-instaladas na imagem PostGIS.
