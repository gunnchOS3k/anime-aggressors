#!/usr/bin/env python3
"""Validate route membership, objectives, handler bindings and source authority."""
import json
from pathlib import Path
from validate_canon import validate,ROOT

def validate_graph():
 validate()
 c=json.loads((ROOT/'game-godot/data/story/v1_campaign.json').read_text())
 kaia=next(route['nodes'] for route in c['routes'] if route['id']=='kaia-windrow')
 interlude=next(index for index,node in enumerate(kaia) if node['id']=='kaia-windrow:pink_revelation')
 assert kaia[interlude-1]['id']=='kaia-windrow:prismatic_gray'
 assert kaia[interlude+1]['id']=='kaia-windrow:impossible_battle_2'
 chapter=kaia[interlude]
 assert chapter['kind']=='INTERACTIVE_DIALOGUE' and chapter['copy_status']=='DRAFT_OWNER_REVIEW'
 assert not {'fighter_hint','pink_working_identity','dialogue_ref','route_complete'} & chapter.keys()
 visible_copy=(chapter['title']+' '+chapter['body']).casefold()
 assert all(term not in visible_copy for term in ('rosamere','primordial pink','first bloom','familiar rose','everlasting origin'))
 assert chapter['watch_seconds']>=len(chapter['body'].split())/3+0.6
 handlers=(ROOT/'game-godot/scripts/story/v1_story_encounter.gd').read_text()
 runtime=(ROOT/'game-godot/scripts/story/v1_campaign_runtime.gd').read_text()
 ids=[]; rows=[]
 for route in c['routes']:
  nodes=route['nodes'];assert len(nodes)==(5 if route['id']=='sevenfold-convergence' else (21 if route['id']=='kaia-windrow' else 20))
  for n in nodes:
   assert n['kind'] in ['STORY_BATTLE','INTERACTIVE_DIALOGUE'] and n['implemented']
   ids.append(n['id'])
   if n['kind']=='STORY_BATTLE':
    contract=n.get('objective_contract','STOCK_WIN')
    assert contract in runtime,contract
    if contract not in ['STOCK_WIN','COSMIC_SURVIVAL']: assert '"'+contract+'"' in handlers,contract
    assert n['opponent'] and (ROOT/('game-godot/data/stages/'+n['stage']+'.json')).exists()
  if route['id']=='sevenfold-convergence':assert set(route['requires'])==set(c['spectral_order']);continue
  loss=route['first_loss']['fighter'];puppets=next(n['puppets'] for n in nodes if n.get('objective_contract')=='PUPPET_IMBALANCE')
  assert len(puppets['yin'])==3 and len(puppets['yang'])==2
  assert set(puppets['yin']+puppets['yang'])==set(c['spectral_order'])-{route['id'],loss}
  assert [n['essence_after'] for n in nodes if 'essence_after' in n]==[1,2,4,6]
  rows.append({'route':route['id'],'declared_nodes':len(nodes),'battle_nodes':sum(n['kind']=='STORY_BATTLE' for n in nodes)})
 assert len(ids)==len(set(ids))==146
 return {'ok':True,'nodes':len(ids),'routes':rows,'presentation_complete':False,'V1_AUTOMATED_READY':False}
if __name__=='__main__':print(json.dumps(validate_graph(),indent=2))
