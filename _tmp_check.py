import json, glob, math, copy, sys, os
sys.path.insert(0,'tools')
import card_cost, content_compile
from pathlib import Path
root=Path('.')
base_model = json.load(open('data/sim/card-cost-model.json'))
keywords = json.load(open('data/generations/gen-01/keywords.json'))
tiers = json.load(open('data/generations/gen-01/tiers.json'))
keywords_by_id = {str(kw['id']): kw for kw in keywords}
tiers_by_id = {str(t['id']): t for t in tiers}
# load compiled cards (current)
cards=[]
for f in glob.glob('data/generations/gen-01/compiled/runtime/cards/*.json'):
    cards.extend(json.load(open(f)))
leaders=json.load(open('data/generations/gen-01/compiled/runtime/leaders.json'))

def check(ppm):
    model=copy.deepcopy(base_model)
    model['points_per_mana']=ppm
    model['ability_points_per_mana']=round(ppm*0.8,3)
    bad=[]
    for defn in cards+leaders:
        # compiler view
        view = content_compile._cost_view_card(
            tier=str(defn['tier']),
            factions=[str(f) for f in defn.get('factions',[defn.get('faction','')])],
            stats=defn.get('stats'),
            keywords=defn.get('keywords',[]),
            abilities=defn.get('abilities',[]),
        )
        bd_comp = card_cost.card_breakdown(view, model, keywords_by_id, tiers_by_id)
        bd_check = card_cost.card_breakdown(defn, model, keywords_by_id, tiers_by_id)
        if bd_comp['suggested_mana_value'] != bd_check['suggested_mana_value'] or bd_comp['suggested_cost'] != bd_check['suggested_cost']:
            bad.append((defn['id'], bd_comp['suggested_mana_value'], bd_check['suggested_mana_value'], bd_comp['total'], bd_check['total']))
    return bad

for ppm in [2.5,2.6,2.7,2.75,2.8,2.9,3.0,3.1,3.2,3.3,3.4]:
    bad=check(ppm)
    print(ppm, 'bad', len(bad))
    for b in bad[:5]: print(' ',b)
