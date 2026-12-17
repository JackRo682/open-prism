import { S3Client, PutObjectCommand, GetObjectCommand, DeleteObjectCommand } from '@aws-sdk/client-s3'
export function bucket(Bucket,config={}) {
  const s3 = new S3Client(config)
  function ref(Key) {
    if (!Key || typeof Key !== 'string' || Key.startsWith('/') || Key.split('/').some(x=>!x || x==='..' || x==='.'))
      throw Error('invalid key')
    return {Bucket, Key}
  }
  return {
    async put(key,Body,options={}) {
      await s3.send(new PutObjectCommand({...ref(key),Body,ContentType:options.httpMetadata?.contentType,
        ServerSideEncryption:'AES256'}))
    },
    async get(key,{range}={}) {
      let Range
      if (range) {
        const {offset,length}=range
        if (!Number.isSafeInteger(offset)||offset<0||!Number.isSafeInteger(length)||length<1||
            !Number.isSafeInteger(offset+length)) throw RangeError('invalid range')
        Range='bytes='+offset+'-'+(offset+length-1)
      }
      try {
        const r=await s3.send(new GetObjectCommand({...ref(key),Range}))
        return {size:r.ContentLength,httpMetadata:{contentType:r.ContentType},
          get body(){return r.Body.transformToWebStream()},
          text:()=>r.Body.transformToString(),
          async arrayBuffer(){const b=await r.Body.transformToByteArray()
            return b.buffer.slice(b.byteOffset,b.byteOffset+b.byteLength)}}
      } catch(e){if(e.name==='NoSuchKey')return null;throw e}
    },
    async delete(key){for(const k of Array.isArray(key)?key:[key])await s3.send(new DeleteObjectCommand(ref(k)))}
  }
}
