# ADR-0018 · Use PostgreSQL trigrams for food search

Accepted 2026-11-22 (#58), option C from #57.

Short, half-typed and misspelled names favor substring and word similarity
matching with a GIN trigram index. Full-text prefixes miss interior matches
and typos. A search service adds operations for a few thousand foods.
Embeddings would require a provider and calls for incomplete names and
brands. Revisit meaning-based lookup with the coach.

Contains matches can put كرز and برز in results for رز. Prefix ranking
helps but whole-word aliases may be needed. Before choosing a host run
`show_trgm` on Arabic text. Even C.UTF-8 can leave LC_CTYPE at C and
ignore Arabic letters. Check [ranking](../design/foods.md#search) against
[search tests](../../backend/tests/test_foods_search.py).
