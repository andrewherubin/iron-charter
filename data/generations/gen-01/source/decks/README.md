# Deck source (RESET-45)

Deck YAML source lives in this folder (schema: `data/schemas/source/deck.schema.json`)
and compiles to dev-only deck JSON under
`data/generations/gen-01/compiled/dev/decks/`. The live legacy decks under
`data/decks/` and the legacy formats remain untouched until the RESET-50
cutover.

All ten reset alpha presets are authored here as explicit card lists with
`status: experimental`:

- `<faction>_starter.yaml` — Reset Solo Starter (`solo_starter_reset`, 40 cards,
  mono, `tier_1` only, 8 copies each of 3 Unit designs + 1 Infrastructure +
  1 Directive/Operation = 24U/8I/8X).
- `<faction>_standard.yaml` — Reset Standard preset (`standard_reset`, 40 cards,
  mono, max 4 copies, 26–28 Units, all 13 faction pool cards, tier totals within
  the 24/16/12 ceilings).

Factions: `commerce`, `government`, `industry`, `military`, `underworld`.
Across each faction's starter + standard, both faction Leaders and both
faction Doctrines are used (split between the two decks).

Edit source YAML, then run:

```bash
python tools/content_compile.py format
python tools/content_compile.py compile
python tools/content_compile.py --check
python tools/content_lint.py
```

Do not edit `compiled/dev/decks/*.json` by hand. Deck legality and shape
contracts are covered by `tests/unit/core/reset_alpha_decks_test.gd` and
`tools/tests/test_reset45_alpha_decks.py`.
