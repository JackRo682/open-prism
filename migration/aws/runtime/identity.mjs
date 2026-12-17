import {createRemoteJWKSet,jwtVerify} from 'jose'

// 계정 연결은 검증된 발급자와 subject 쌍으로만 수행한다.
export function identity(issuer,audience,db,keys) {
  if (!/^https:\/\/cognito-idp\.ap-northeast-2\.amazonaws\.com\/ap-northeast-2_[A-Za-z0-9]+$/.test(issuer)
      || !audience || !db) throw Error('invalid identity configuration')
  const jwks=keys ?? createRemoteJWKSet(new URL(issuer+'/.well-known/jwks.json'))
  return async headers=>{
    const match=/^Bearer ([\w.-]{1,8192})$/.exec(headers.get('authorization')||'')
    if (!match) return null
    let payload
    try {
      payload=(await jwtVerify(match[1],jwks,{issuer,audience,algorithms:['RS256'],
        requiredClaims:['exp','iat','sub','token_use']})).payload
    } catch {return null}
    if(payload.token_use!=='id'||payload.email_verified!==true||typeof payload.email!=='string'||
       !payload.email||!payload.sub||typeof payload.sub!=='string')return null
    const row=await db.prepare('SELECT user_id FROM identity_links WHERE issuer=? AND subject=?')
      .bind(issuer,payload.sub).first()
    if(!row)return null
    return {userId:row.user_id,email:payload.email,displayName:payload.email,fullName:null}
  }
}
