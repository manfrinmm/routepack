# Stack tecnológica — RoutePack

Referência: seção 7 da [arquitetura proposta](../arquitetura_routepack.md). Esta é a lista inicial de tecnologias permitidas para o MVP, não um inventário de dependências instaladas.

| Área                          | Tecnologias                                                         |
| ----------------------------- | ------------------------------------------------------------------- |
| Frontend e build              | React, TypeScript, Vite                                             |
| Navegação e dados             | React Router, Axios, TanStack Query                                 |
| Formulários e interface       | React Hook Form, Zod, shadcn/ui, Tailwind CSS                       |
| Mapas                         | Google Maps JavaScript API, `@vis.gl/react-google-maps`             |
| Backend e persistência        | Ruby, Ruby on Rails em modo API, Active Record, PostgreSQL, PostGIS |
| Autenticação e autorização    | Devise, Pundit                                                      |
| Processamento assíncrono      | Redis, Sidekiq                                                      |
| Geocodificação e roteirização | Google Geocoding API, Routes API, Route Optimization API            |
| Integração HTTP no backend    | Faraday, googleauth                                                 |
| Testes e contratos            | RSpec, OpenAPI / Swagger                                            |
| Containers e orquestração     | Docker, Docker Compose                                              |

## Versões

- O Compose de desenvolvimento usa Ruby 3.4, Rails 8.1, Node.js 24, PostgreSQL 17 com PostGIS 3.5 e Redis 7.4. Dependências de aplicação são resolvidas pelos lockfiles de Bundler e npm.
- O adaptador `activerecord-postgis-adapter` expõe os pontos geográficos ao Active Record; `csv` e `roo` leem os formatos da importação. O scaffolding Vite inclui Oxlint para lint do TypeScript.
- OR-Tools não é dependência do MVP.
