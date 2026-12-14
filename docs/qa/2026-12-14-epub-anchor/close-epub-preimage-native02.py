import pathlib,json,hashlib,subprocess,os,datetime,time,signal
root=pathlib.Path('/Users/m1/builds/vreader-omer-v5-epub-anchor-7f1757a3');ev=root/'evidence';name='epub-preimage-native02';source=ev/(name+'-result.json');result=json.loads(source.read_text());controller=root/('close-'+name+'.py');assert not controller.exists();controller.write_text(pathlib.Path(__file__).read_text())
pid=result['controller_pid'];child=result['child_pid'];pg=result['child_pgid']
for p in [pid,child]:
 try:os.kill(p,0);raise RuntimeError('terminal controller/child still present:'+str(p))
 except ProcessLookupError:pass
def census():
 q=subprocess.run(['/bin/ps','-axo','pid=,ppid=,pgid=,lstart=,command='],text=True,capture_output=True,timeout=7);assert q.returncode==0
 return [line.strip() for line in q.stdout.splitlines() if len(line.split(None,8))==9 and line.split(None,8)[2]==str(pg)]
remaining=census();actions=[];birth=' '.join(result['child_identity'].strip().split(None,8)[3:8]);start=datetime.datetime.strptime(birth,'%a %b %d %H:%M:%S %Y')
for row in remaining:
 a=row.split(None,8);p=int(a[0]);b=' '.join(a[3:8]);delta=(datetime.datetime.strptime(b,'%a %b %d %H:%M:%S %Y')-start).total_seconds()
 assert a[1]=='1' and a[2]==str(pg) and a[8]=='sleep '+str(result['watchdog_seconds']) and 0<=delta<=2,row
 q=subprocess.run(['/bin/ps','-p',str(p),'-o','pid=,ppid=,pgid=,lstart=,command='],text=True,capture_output=True,timeout=5);assert q.stdout.strip()==row
 os.kill(p,signal.SIGTERM);actions.append({'pid':p,'signal':'SIGTERM','exact_identity':row,'reason':'Original wrapper orphan watchdog after terminal test, exact ownPG and same birth window. No foreign process targeted.'})
if actions:time.sleep(.35)
known=[pid,child]+[a['pid'] for a in actions];observations=[]
for i in range(2):
 for p in known:
  try:os.kill(p,0);raise RuntimeError('own PID still present:'+str(p))
  except ProcessLookupError:pass
 try:os.killpg(pg,0);raise RuntimeError('own PG still present:'+str(pg))
 except ProcessLookupError:pass
 observations.append({'at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'pids_absent':known,'pgid_absent':pg})
 if i==0:time.sleep(.3)
q=subprocess.run(['/usr/bin/xcrun','simctl','list','devices','-j'],capture_output=True,text=True,timeout=8);assert q.returncode==0
device=next(x for a in json.loads(q.stdout)['devices'].values() for x in a if x['udid']==result['simulator']['udid']);assert device['state']=='Shutdown'
m=json.loads((root/'preimage/manifest.json').read_text());assert all(hashlib.sha256((root/'preimage'/entry['destination']).read_bytes()).hexdigest()==entry['sha256'] for entry in m['source_inputs'])
c={'at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'result_sha256':hashlib.sha256(source.read_bytes()).hexdigest(),'observations':observations,'owned_orphan_cleanup':actions,'simulator':{'udid':device['udid'],'state':device['state']},'source_pins_exact':len(m['source_inputs']),'remaining_ram_bytes':0,'remaining_new_bytes':0}
p=ev/(name+'-closure.json');assert not p.exists();p.write_text(json.dumps(c,indent=2))
records=[json.loads(x.split('VREADER_EPUB_WK_ANCHOR ',1)[1]) for x in result['anchor_measurements']];assert len(records)==14
print(json.dumps({'closure':c,'path':str(p),'sha256':hashlib.sha256(p.read_bytes()).hexdigest(),'measurements':[{'operation':a['operation'],'direction':a['direction'],'tailHeight':a['tailHeight'],'delta':a['after']['top']-a['before']['top'] if 'before' in a else None,'scrollTop':a['after']['scrollTop'],'after_top':a['after']['top']} for a in records]}))
