import fs from 'node:fs'
import path from 'node:path'
import {spawnSync} from 'node:child_process'
import assert from 'node:assert/strict'
import os from 'node:os'
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'odin-mcp-'))
function run(cmd,args,input) {
  const r = spawnSync(cmd,args,{input,encoding:'utf8',timeout:120000})
  if(r.stderr) process.stderr.write(r.stderr)
  if(r.status !== 0) throw Error(r.error??r.stdout+' exit '+r.status)
  return r.stdout
}
try {
  const base = path.join(process.argv[2],'schema/2026-07-28/examples')
  const rows = []
  for(const name of fs.readdirSync(base)){
    for(const f of fs.readdirSync(path.join(base,name))){
      const obj=JSON.parse(fs.readFileSync(path.join(base,name,f)))
      rows.push(name+'\t'+JSON.stringify(obj))
    }
  }
  assert.equal(rows.length,131)
  const data = path.join(tmp,'fixtures.tsv')
  fs.writeFileSync(data,rows.join('\n'))
  const build = dir=>{
    const out=path.join(tmp,path.basename(dir)+(process.platform==='win32'?'.exe':''))
    run('odin',['build',dir,'-collection:mcp=.','-strict-style','-vet','-out:'+out])
    return out
  }
  console.log(run(build('tests/fixtures'),[data]))
  const exe=build('examples/echo')
  const req=(id,method,extra={})=>JSON.stringify({jsonrpc:'2.0',id,method,params:{
    _meta:{'io.modelcontextprotocol/protocolVersion':'2026-07-28','io.modelcontextprotocol/clientCapabilities':{}},...extra}})
  const message='🌿 "hello"\n'+'a'.repeat(10000)
  const frames=[req(1,'server/discover'),req(2,'tools/list'),'{',
    JSON.stringify({jsonrpc:'2.0',method:'notifications/cancelled',params:{requestId:1}}),
    req('x','tools/call',{name:'echo',arguments:{message}})]
  const out=run(exe,[],frames.join('\n')+'\n').trim().split('\n').map(x=>JSON.parse(x))
  assert.equal(out.length,4)
  assert.deepEqual(out[0].result.capabilities.tools,{})
  assert.equal(out[1].result.tools[0].name,'echo')
  assert.equal(out[2].error.code,-32700)
  assert.equal(out[3].id,'x')
  assert.equal(out[3].result.content[0].text,message)
  console.log('stdio integration passed')
} finally { fs.rmSync(tmp,{recursive:true,force:true}) }
