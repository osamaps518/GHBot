# ADR-0001 · Use Python and FastAPI for the backend

Accepted 2026-10-07.

The expected workload spends most of its time waiting for PostgreSQL and,
eventually, model calls. Python also gives our small team libraries for
cleaning food data, retrieval and evaluating coach answers.

Go, Java with Spring Boot and C# with ASP.NET Core offer more raw throughput
in [framework benchmarks](https://www.techempower.com/benchmarks/). We
accept less CPU headroom. The original estimate of a few milliseconds of
language overhead was an expectation, not a GHBot measurement.

See the [application factory](../../backend/src/ghbot/main.py). Profile
queries and indexes first if latency grows. Reconsider if application CPU
dominates.
