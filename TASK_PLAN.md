# Task Plan: Iron Charter Mechanics & UI Improvements

**Task ID:** 8aae306a-5767-48c4-b3e7-27df1965f335
**Date:** 2026-12-31
**Status:** Planning complete, execution in progress

## Overview
Designer feedback on Gen-1 reset alpha identifies UI bugs blocking gameplay, card database display issues, and multiple mechanics/balance concerns requiring redesign.

## Priority Order
1. **UI bugs blocking gameplay** (CRITICAL - game unplayable)
2. **Card database dual card display** (HIGH - public facing)
3. **Mechanics redesign** (HIGH - core gameplay)
4. **Card balance adjustments** (MEDIUM - tuning)
5. **UI visual improvements** (MEDIUM - polish)
6. **Balance pass & testing** (REQUIRED - validation)

---

## Work Streams

### 1. UI Bugs Investigation & Fix
**Priority:** CRITICAL  
**Owner:** UI subagent  
**Files:** `src/ui/*.gd`, `src/ui/*.tscn`  
**Deliverables:**
- [ ] Identify all UI bugs interrupting gameplay
- [ ] Fix critical bugs blocking play
- [ ] Test full match flow GUI
- [ ] Document bugs found and fixes applied

**Notes:** Designer reports "other UI bugs as well that interrupt the game and make it unplayable" - need systematic investigation

---

### 2. Card Database Display Fixes
**Priority:** HIGH  
**Owner:** Site/Content subagent  
**Files:** `tools/build_site_cards.py`, `site/cards.html`  
**Issues:**
- [ ] Dual cards show only one cost symbol instead of both factions
  - Should display: "1 Government + 1 Underworld" not just "1 Government"
  - Cost must show ALL faction pips
- [ ] Missing keywords display
  - All keywords should be visible on card display
- [ ] Mechanics not properly explained
  - Need better rules text formatting/explanations

**Deliverables:**
- Fixed site generation script
- Regenerated `site/cards.html`
- Test: all dual cards show both faction costs

---

### 3. Mechanics Redesign
**Priority:** HIGH  
**Owner:** Core Rules subagent  
**Files:** `GAME_RULES.md`, `src/core/*.gd`, `data/schemas/*.json`, `docs/design-reset/CANONICAL_LEXICON.md`

#### 3.1 Keyword Changes
- [ ] **Breakthrough N → Trample**
  - Rename and generalize mechanic
  - Update all cards with Breakthrough
  - Update rules documentation
  
- [ ] **Add Haste mechanic**
  - Define: "This unit can attack the turn it enters play"
  - Add to keyword registry
  - Balance: likely 1-2 cards initial
  
- [ ] **Add Vigilance mechanic**
  - Define: "This unit can block even if it attacked this turn" (or similar)
  - Designer note: "don't really like Vigil, it seems kinda boring and leans towards stalling"
  - May need to revise existing Vigil implementation
  
- [ ] **Revise Vigil** (existing)
  - Designer: "boring and leans towards stalling"
  - Options: remove, replace with Vigilance, or redesign
  
- [ ] **Revise Refit**
  - Designer: "not fun or interesting"
  - Currently: move +1/+1 counters
  - Options: redesign effect or remove from keyword list
  
- [ ] **Revise Pin**
  - Designer: "seems really weak and not fun"
  - Currently: prevents unit from attacking/blocking
  - Options: strengthen effect, add upside, or redesign

#### 3.2 Resource System Changes
- [ ] **Resource caps review**
  - Designer: "doesn't seem like a strange way to balance the game"
  - Current: Command cap 5, Leverage cap 6
  - Options: remove caps, raise caps, or keep with justification

#### 3.3 Currency Strength
- [ ] **Currencies/Leverage buff**
  - Designer: "feel kind of weak or like background effects"
  - Underworld specifically: "hard to get leverage and/or spend it on anything meaningful"
  - Actions:
    - Increase Leverage generation
    - Add more meaningful Leverage sinks
    - Make Leverage effects more impactful

---

### 4. Card Balance Adjustments
**Priority:** MEDIUM  
**Owner:** Balance subagent  
**Files:** `data/generations/gen-01/source/cards/*.yaml`, `data/generations/gen-01/source/leaders/*.yaml`, `data/generations/gen-01/source/doctrines/*.yaml`

#### 4.1 Leader Movement Values
- [ ] **Leaders should not all have MV2**
  - Current: all 10 Leaders have base MV2
  - Action: Vary MV based on Leader role/power level
  - Target: Range MV1-MV3 based on design

#### 4.2 Doctrine Buffs
- [ ] **Doctrines feel weak**
  - Designer: "They should all be roughly the same MV, they might need a buff across the board"
  - Action: Review all 10 Doctrines
  - Buff passive effects to be more impactful
  - Ensure consistent MV valuation

#### 4.3 Game Speed
- [ ] **Game should move faster**
  - Designer: "Generally, I want the game to move a little faster still"
  - Actions:
    - Review resource generation rates
    - Review card costs vs power
    - Consider reducing starting life (currently 24)
    - Review turn structure for bottlenecks

---

### 5. UI Visual & Functional Improvements
**Priority:** MEDIUM  
**Owner:** UI subagent  
**Files:** `src/ui/*.gd`, `src/ui/*.tscn`, `src/ui/theme.gd`  
**Deliverables:**
- [ ] Visual polish pass
- [ ] Functional improvements
- [ ] Better card display/zoom
- [ ] Improved feedback animations
- [ ] Better action clarity

---

### 6. Balance Pass & Testing
**Priority:** REQUIRED  
**Owner:** Balance/Testing subagent  
**Files:** `tools/balance_report.py`, `tools/sim.py`, `tests/`  
**Deliverables:**
- [ ] Run full balance simulation
- [ ] Generate balance report
- [ ] Verify all mechanics changes work
- [ ] Run full test suite `python tools/ci.py`
- [ ] Document any regressions

---

## Git & PR Requirements
- Branch: `task/8aae306a-orchestrate-these-changes-for-Iron-Charter-the` (already checked out)
- Commit convention: `feat: <summary>` or `fix: <summary>`
- Never push to `main`
- PR required with:
  - Task ID
  - Summary of changes
  - Files changed
  - Tests run
  - PR URL in final report

---

## Risks & Dependencies
1. **UI bugs** may require deep debugging - could block other work
2. **Mechanics changes** require schema updates, content updates, rules docs, and tests
3. **Balance changes** require full simulation pass to verify no breaks
4. **Cascading changes**: keyword changes affect many cards
5. **Time**: This is a large task requiring multiple iterations

---

## Success Criteria
- [ ] Game is playable without UI crashes
- [ ] Card database correctly shows dual cards
- [ ] All new mechanics implemented and tested
- [ ] Cards updated with new mechanics
- [ ] Leaders/Doctrines rebalanced
- [ ] Full test suite passes
- [ ] Balance report generated
- [ ] PR opened with all changes
