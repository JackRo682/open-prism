import pg from 'pg'

// 앱의 고정 SQL만 받는다. 사용자 값은 항상 별도 바인딩한다.
export function translate(sql) {
  if (!/^\s*(select|insert|update|delete)\b/i.test(sql) || /;|--|\/\*|\$\d/i.test(sql))
    throw Error('unsupported statement')
  let count = 0
  let query = sql.replace(/'(?:''|[^'])*'|\?/g, part => part === '?' ? '$' + (++count) : part)
  query = query.replace(/\bAS ([a-z]+[A-Z]\w*)\b/g, 'AS "$1"')
    .replace(/\bLIKE\b/g, 'ILIKE')
    .replace(/\bjson_patch\(/g, 'prism_import.json_patch(')
  if (/INSERT INTO rate_limits/i.test(query)) {
    query = query.replace(/count=count\+1/g,'count=rate_limits.count+1')
      .replace(/ELSE count\+1/g,'ELSE rate_limits.count+1')
      .replace(/(?<!\.)\bexpires_at\s*</g,'rate_limits.expires_at<')
      .replace(/ELSE expires_at END/g,'ELSE rate_limits.expires_at END')
      .replace(/\bcount</g,'rate_limits.count<')
  }
  return query
}

const types = {getTypeParser(oid,format) {
  if (![20,1700].includes(oid)) return pg.types.getTypeParser(oid,format)
  return value => {
    const n = Number(value)
    if (!Number.isSafeInteger(n)) throw RangeError('unsafe database integer')
    return n
  }
}}

export function database(config) {
  const pool = new pg.Pool({...config, types, max:5, connectionTimeoutMillis:5000,
    options:'-c search_path=prism_import,pg_catalog -c statement_timeout=10000 -c lock_timeout=5000'})
  pool.on('error', () => console.error('PostgreSQL connection lost'))
  async function batch(items) {
    const client = await pool.connect()
    let discard = false
    try {
      await client.query('BEGIN')
      // 기존 D1 쓰기 순서를 유지한다. 공유 한도 확인과 적립 처리도 직렬화한다.
      if (items.some(x=>!/^select\b/i.test(x.text.trim())))
        await client.query('SELECT pg_advisory_xact_lock(2750041)')
      const out = []
      for (const {text,values} of items) {
        const r = await client.query({text, values})
        out.push({success:true,results:r.rows,meta:{changes:r.command==='SELECT'?0:r.rowCount}})
      }
      await client.query('COMMIT')
      return out
    } catch (err) {
      try { await client.query('ROLLBACK') } catch { discard = true }
      throw err
    } finally { client.release(discard) }
  }
  function statement(text,values=[]) {
    return {text, values, bind(...args){return statement(text,args)},
      async all(){return (await batch([this]))[0]},
      async run(){return this.all()},
      async first(column){const row=(await this.all()).results[0]
        return column ? row?.[column] ?? null : row ?? null}}
  }
  return {prepare:sql=>statement(translate(sql)),batch,close:()=>pool.end()}
}
