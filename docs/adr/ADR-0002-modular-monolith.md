# ADR-0002 · Build the backend as a modular monolith

Accepted. [ADR-0015](ADR-0015-foods-table.md) replaced the planned nutrition boundary on 2026-11-18.

One FastAPI process runs auth, profiles, targets, foods and food_log.
Two developers can deploy them together and use plain function calls.
Microservices would buy independent releases at the cost of network
failures, more deployments and distributed consistency problems.

## Boundaries inside the process

Each package publishes its interface through `__init__.py` (2026-10-21,
#6, route listings added 2026-11-22, #82). Callers must use that interface
even though Python allows deeper imports. Review the
[auth exports](../../backend/src/ghbot/auth/__init__.py) as an example.

Keep HTTP translation at the module edge (2026-11-09, #45, schemas added
2026-11-22, #83). A global error hierarchy would couple modules and catching
everything in each route would repeat dependency errors. Local translation
preserves FastAPI's own 401 and 422 responses and keeps use cases independent
of HTTP. See [module responsibilities](../design/README.md#module-boundaries).

Revisit when teams need independent deployments. A background task can
run separately against the same code and database without splitting a service.
