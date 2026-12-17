import {readFileSync,writeFileSync} from 'node:fs'
const file='app/chatgpt-auth.ts'
const src=readFileSync(file,'utf8')
const line='return readPlatformIdentity(await headers(), env);'
if(src.split(line).length!==2) throw Error('인증 코드 변경 확인 필요')
writeFileSync(file,src.replace(line,'return (globalThis as typeof globalThis & { __prismIdentity?: (h: Awaited<ReturnType<typeof headers>>) => Promise<ChatGPTUser|null> }).__prismIdentity?.(await headers()) ?? null;'))
