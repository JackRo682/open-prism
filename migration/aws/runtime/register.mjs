import {readFileSync} from 'node:fs'
import {database} from './database.mjs'
import {identity} from './identity.mjs'
import {bucket} from './storage.mjs'
const cfg=process.env
const bindings={}
if(cfg.PRISM_PG_HOST) {
  bindings.DB=database({host:cfg.PRISM_PG_HOST,port:5432,database:'rehearsal',
    user:cfg.PRISM_PG_USER,password:cfg.PRISM_PG_PASSWORD,
    ssl:{rejectUnauthorized:true,ca:readFileSync('/opt/prism/rds.pem','utf8')}})
}
if(cfg.PRISM_BUCKET) bindings.BUCKET=bucket(cfg.PRISM_BUCKET,{region:'ap-northeast-2'})
globalThis.__prismBindings=Object.freeze(bindings)
globalThis.__prismIdentity=cfg.PRISM_ISSUER
  ? identity(cfg.PRISM_ISSUER,cfg.PRISM_CLIENT,bindings.DB) : async()=>null
