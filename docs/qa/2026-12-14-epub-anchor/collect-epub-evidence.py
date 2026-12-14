import pathlib,json,hashlib,shutil,tarfile,datetime
root=pathlib.Path('/Users/m1/builds/vreader-omer-v5-epub-anchor-7f1757a3')
out=root/'delivery';assert not out.exists();out.mkdir()
ev=root/'evidence'
current=json.loads((ev/'epub-current-native01-result.json').read_text());pre=json.loads((ev/'epub-preimage-native02-result.json').read_text())
assert current['exit_code']==0 and current['test_summary']['passedTests']==18 and current['test_summary']['failedTests']==0
assert current['test_summary']['devicesAndConfigurations'][0]['passedTests']==29
assert pre['test_summary']['passedTests']==10 and pre['test_summary']['failedTests']==8
assert pre['test_summary']['devicesAndConfigurations'][0]['passedTests']==13 and pre['test_summary']['devicesAndConfigurations'][0]['failedTests']==16
for phase in ['epub-preimage-native01','epub-preimage-native02','epub-current-native01']:
 c=json.loads((ev/(phase+'-closure.json')).read_text());assert c['remaining_ram_bytes']==0 and c['remaining_new_bytes']==0 and c['simulator']['state']=='Shutdown'
for variant in ['preimage','current']:
 src=root/variant;dest=out/'fixture'/variant;dest.mkdir(parents=True)
 manifest=json.loads((src/'manifest.json').read_text())
 assert manifest['production_files']==10 and manifest['test_function_count']==18 and manifest['expected_parameterized_invocations']==29
 for entry in manifest['files']:
  s=src/entry['path'];assert s.stat().st_size==entry['bytes'] and hashlib.sha256(s.read_bytes()).hexdigest()==entry['sha256']
  d=dest/entry['path'];d.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(s,d)
 shutil.copy2(src/'manifest.json',dest/'manifest.json')
 d=dest/'tools';d.mkdir();shutil.copy2(src/'tools/run-tests-owned-no-validation-bypass.sh',d/'run-tests-owned-no-validation-bypass.sh')
for p in sorted(root.glob('run-epub-*.py'))+sorted(root.glob('close-epub-*.py'))+sorted(root.glob('epub-*-profile.json')):
 shutil.copy2(p,out/p.name)
(dest:=out/'evidence').mkdir()
for p in sorted(ev.iterdir()):
 if p.is_file() and p.suffix in ['.json','.log','.swift','.diff']:
  shutil.copy2(p,dest/p.name)
def measures(result):
 rows=[json.loads(x.split('VREADER_EPUB_WK_ANCHOR ',1)[1]) for x in result['anchor_measurements']]
 assert len(rows)==14
 return {(x['operation'],x['direction'],x['tailHeight']):x for x in rows}
red=measures(pre);green=measures(current);assert set(red)==set(green) and len(red)==14
pairs=[]
for key in sorted(red):
 a,b=red[key],green[key]
 d=lambda x: x['after']['top']-x['before']['top'] if 'before' in x else None
 if 'before' in b:
  assert abs(d(b))<=1 and b['after']['text'].encode('utf-16-le')==b['before']['text'].encode('utf-16-le')
 else:assert b['after']['scrollTop']==0 and b['after']['top']>=-1
 pairs.append({'operation':key[0],'direction':key[1],'tailHeight':key[2],'preimage_delta_css_px':d(a),'current_delta_css_px':d(b),'preimage_after_scrollTop':a['after']['scrollTop'],'current_after_scrollTop':b['after']['scrollTop'],'preimage':a,'current':b})
comparison={'at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'source_commit':'a99bb4e37222a9e71bc0fd6bb375daa74789efdd','preimage_source_sha256':'e05a765d4efa8391e293efdfa6698f31dc004b47b581352b1cd42c95cfa7d431','current_source_sha256':'a4844113a0bd54f130960fed1488437302075349de147eb0d323974341ed6f34','fixture_sha256':'394f530cf2686675943c1c1e9d35fa913f0c0bf6bba78de11dcef129f3ea5cdb','same_test_bodies':True,'definitions':18,'parameter_invocations':29,'webKit_invocations':14,'preimage_definitions_pass_fail':[10,8],'preimage_invocations_pass_fail':[13,16],'current_definitions_pass_fail':[18,0],'current_invocations_pass_fail':[29,0],'pairs':pairs,'scope':'Native WKWebView/JSC component; current production engine unchanged. Not a touch/gesture, coordinator, full-app, long-soak, sanitizer, physical-device or release acceptance.'}
(dest/'paired-native-comparison.json').write_text(json.dumps(comparison,indent=2,ensure_ascii=False))
manifest={'created':datetime.datetime.now(datetime.timezone.utc).isoformat(),'files':[{'path':str(p.relative_to(out)),'bytes':p.stat().st_size,'sha256':hashlib.sha256(p.read_bytes()).hexdigest()} for p in sorted(out.rglob('*')) if p.is_file()]}
(out/'delivery-manifest.json').write_text(json.dumps(manifest,indent=2));archive=root/'epub-anchor-delivery-v1.tar.gz';assert not archive.exists()
with tarfile.open(archive,'w:gz') as t:t.add(out,arcname='delivery')
receipt={'at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'archive':str(archive),'bytes':archive.stat().st_size,'sha256':hashlib.sha256(archive.read_bytes()).hexdigest(),'manifest_sha256':hashlib.sha256((out/'delivery-manifest.json').read_bytes()).hexdigest(),'files':len(manifest['files']),'current_source_unchanged':current['source_unchanged'],'fixture_sha256':comparison['fixture_sha256']}
(root/'epub-anchor-delivery-v1.json').write_text(json.dumps(receipt,indent=2));print(json.dumps(receipt))
