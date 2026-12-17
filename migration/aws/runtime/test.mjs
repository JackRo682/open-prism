import assert from 'node:assert/strict'
import {readFileSync,readdirSync} from 'node:fs'
import {database,translate} from './database.mjs'
import {identity} from './identity.mjs'
import {bucket} from './storage.mjs'
import {generateKeyPair,SignJWT} from 'jose'
import {S3Client,CreateBucketCommand} from '@aws-sdk/client-s3'
import pg from 'pg'
const config={connectionString:process.env.RESTORE_DSN}
const client=new pg.Client(config)
await client.connect()
await client.query('SET search_path=prism_import,pg_catalog')
const db=database(config)
try {
  const queries=new Set()
  for (const folder of ['app/api','lib']) {
    for (const file of readdirSync(folder,{recursive:true}).filter(x=>x.endsWith('.ts'))) {
      const source=readFileSync(folder+'/'+file,'utf8')
      for(const m of source.matchAll(/\.prepare\(\s*(['"\x60])((?:\\.|(?!\1)[^\\])*)\1/g)) {
        const q=m[2].replaceAll('\\\\','\\')
        if(q.includes('$'+'{')) continue
        queries.add(q)
      }
    }
  }
  assert.ok(queries.size>=90)
  let errors=0
  for(const q of queries) {
    try{await client.query('PREPARE rehearsal_stmt AS '+translate(q));await client.query('DEALLOCATE rehearsal_stmt')}
    catch(e){console.log('SQL compilation failed',e.message,q.slice(0,120));errors++}
  }
  console.log('Static queries checked:', queries.size)
  assert.equal(errors,0)
  const add=db.prepare('INSERT INTO rate_limits (key,count,expires_at) VALUES (?,1,?) ON CONFLICT(key) DO UPDATE SET count=count+1 WHERE count<20 RETURNING count')
  const result=await Promise.all(Array.from({length:25},()=>add.bind('counter',1800000000000).first()))
  assert.equal(result.filter(Boolean).length,20)
  const insert=db.prepare('INSERT INTO rate_limits (key,count,expires_at) VALUES (?,1,?)').bind('rollback',1)
  await assert.rejects(db.batch([insert,insert]),{code:'23505'})
  assert.equal(await db.prepare('SELECT count FROM rate_limits WHERE key=?').bind('rollback').first(),null)
  const patch=await db.prepare('SELECT json_patch(?,?) AS result').bind('{"a":{"x":1,"y":2}}','{"a":{"y":null,"z":3}}').first('result')
  assert.deepEqual(JSON.parse(patch),{a:{x:1,z:3}})
  const issuer='https://cognito-idp.ap-northeast-2.amazonaws.com/ap-northeast-2_fixture'
  const {privateKey,publicKey}=await generateKeyPair('RS256')
  const verify=identity(issuer,'app',db,publicKey)
  const token=async(sub,aud='app',exp='2m')=>new Headers({authorization:'Bearer '+await new SignJWT({token_use:'id',email_verified:true,email:'user@example.invalid'}).setProtectedHeader({alg:'RS256'}).setSubject(sub).setIssuer(issuer).setAudience(aud).setIssuedAt().setExpirationTime(exp).sign(privateKey)})
  await client.query('INSERT INTO identity_links VALUES ($1,$2,$3)',[issuer,'sub1','owner'])
  assert.equal((await verify(await token('sub1'))).userId,'owner')
  assert.equal(await verify(await token('unlinked')),null)
  assert.equal(await verify(await token('sub1','other')),null)
  assert.equal(await verify(await token('sub1','app','-1m')),null)
  assert.equal(await verify(new Headers({'oai-authenticated-user-id':'owner'})),null)
  const select=db.prepare('SELECT id FROM conversations WHERE user_id=?')
  assert.equal((await select.bind('owner').first()).id,'c')
  assert.equal(await select.bind('other').first(),null)
  console.log('Transaction rollback, quota, JSON merge, identity and ownership passed')
  const cfg={endpoint:'http://127.0.0.1:5000',region:'us-east-1',forcePathStyle:true,credentials:{accessKeyId:'test',secretAccessKey:'test'}}
  const Bucket='prism-test'
  await new S3Client(cfg).send(new CreateBucketCommand({Bucket}))
  const store=bucket(Bucket,cfg)
  await store.put('user/item','hello')
  assert.equal(await (await store.get('user/item')).text(),'hello')
  assert.equal(await (await store.get('user/item',{range:{offset:1,length:2}})).text(),'el')
  await store.delete('user/item')
  assert.equal(await store.get('user/item'),null)
  console.log('S3 emulator write, read, range and deletion passed')
} finally {await client.end();await db.close()}
