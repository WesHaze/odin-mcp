import assert from 'node:assert/strict'
import {spawn,execFileSync} from 'node:child_process'
import {once} from 'node:events'
import {mkdtempSync,rmSync} from 'node:fs'
import {request} from 'node:http'
import {tmpdir} from 'node:os'
import {join} from 'node:path'
import {createInterface} from 'node:readline'

const dir = mkdtempSync(join(tmpdir(), 'odin-mcp-http-'))
const binary = join(dir, process.platform === 'win32' ? 'server.exe' : 'server')
const version = '2026-07-28'
const meta = {'io.modelcontextprotocol/protocolVersion':version,'io.modelcontextprotocol/clientCapabilities':{}}
let child
let base
function send(method, params={}, headers={}, verb='POST', path='/mcp', raw) {
  const data = raw ?? JSON.stringify({jsonrpc:'2.0',id:1,method,params:{_meta:meta,...params}})
  const h = {'Content-Type':'application/json; charset=utf-8',Accept:'application/json, text/event-stream',
    'Mcp-Method':method,'MCP-Protocol-Version':version,...headers}
  return new Promise((resolve,reject)=>{
    const req=request(new URL(path,base),{method:verb,headers:h,agent:false},res=>{
      res.setEncoding('utf8')
      let body=''
      res.on('data',chunk=>{body+=chunk})
      res.on('error',reject)
      res.on('end',()=>resolve({status:res.statusCode,headers:res.headers,body}))
    })
    req.setTimeout(8000,()=>req.destroy(Error('response timeout')))
    req.on('error',reject)
    req.end(verb==='POST'?data:undefined)
  })
}

try {
  execFileSync('odin',['build','examples/http_echo','-collection:mcp=.','-strict-style','-vet','-out:'+binary],{stdio:'inherit'})
  child=spawn(binary,['--ephemeral'],{stdio:['ignore','pipe','inherit']})
  const lines=createInterface({input:child.stdout})
  const [url]=await Promise.race([
    once(lines,'line',{signal:AbortSignal.timeout(15000)}),
    once(child,'exit').then(([code])=>{throw Error('server exited '+code)})
  ])
  base=new URL(url)
  assert.equal(base.hostname,'127.0.0.1')
  assert.equal(base.pathname,'/mcp')
  const discover=await send('server/discover')
  assert.equal(discover.status,200,discover.body)
  assert.equal(discover.headers['content-type'],'application/json')
  assert.deepEqual(JSON.parse(discover.body).result.supportedVersions,[version])
  const tool=await send('tools/list')
  assert.equal(JSON.parse(tool.body).result.tools[0].name,'echo')
  const call=(message,headers={})=>send('tools/call',{name:'echo',arguments:{message}},{'Mcp-Name':'echo',...headers})
  await Promise.all(['hello','a'.repeat(65000),'🌿 "Odin"\nMCP'].map(async message=>{
    const r=await call(message)
    assert.equal(r.status,200)
    assert.equal(JSON.parse(r.body).result.content[0].text,message)
  }))
  const mismatch=await call('blocked',{'Mcp-Name':'wrong'})
  assert.equal(mismatch.status,400)
  assert.equal(JSON.parse(mismatch.body).error.code,-32020)
  assert.equal((await call('blocked',{'Mcp-Name':['echo','echo']})).status,400)
  assert.equal((await call('blocked',{Origin:'https://example.org'})).status,403)
  assert.equal((await call('blocked',{Accept:'application/json, text/event-stream;q=0'})).status,406)
  assert.equal((await call('blocked',{Accept:'application/json, text/event-stream;Q=0.00'})).status,406)
  assert.equal((await call('valid',{Accept:'application/json, text/event-stream;q=0.5'})).status,200)
  assert.equal((await call('blocked',{'Content-Type':'text/plain'})).status,415)
  for(const verb of ['GET','DELETE']){
    const r=await send('tools/list',{}, {},verb)
    assert.equal(r.status,405)
    assert.equal(r.headers.allow,'POST')
  }
  assert.equal((await send('tools/list',{}, {},'POST','/other')).status,404)
  assert.equal((await send('unknown')).status,404)
  const cancel=JSON.stringify({jsonrpc:'2.0',method:'notifications/cancelled',params:{requestId:1}})
  assert.equal((await send('notifications/cancelled',{}, {},'POST','/mcp',cancel)).status,400)
  const invalid=await send('tools/list',{}, {},'POST','/mcp','{')
  assert.equal(JSON.parse(invalid.body).error.code,-32700)
  const stream=await send('subscriptions/listen',{notifications:{toolsListChanged:true}})
  assert.equal(stream.status,200)
  assert.equal(stream.headers['content-type'],'text/event-stream')
  const events=stream.body.trim().split('\n\n').map(line=>JSON.parse(line.slice(6)))
  assert.equal(events.length,2)
  assert.equal(events[0].method,'notifications/subscriptions/acknowledged')
  assert.equal(events[0].params._meta['io.modelcontextprotocol/subscriptionId'],1)
  assert.equal(events[1].result.resultType,'complete')
  assert.equal((await send('server/discover')).status,200)
  console.log('Native HTTP and SSE integration passed')
} finally {
  if(child?.pid && child.exitCode===null && !child.signalCode){
    const closed=once(child,'close')
    child.kill()
    await closed
  }
  rmSync(dir,{recursive:true,force:true})
}
