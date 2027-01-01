const root = '/templates/raw/'
const maxBytes = 50 * 1024 * 1024
const ignored = /^(?:\.|__MACOSX$|node_modules$|_minted(?:-|$)|.*\.(?:aux|log|fls|fdb_latexmk|synctex(?:\.gz)?|blg|toc|lof|lot|nav|snm|vrb|bcf|run\.xml)$)/i
const safe = name => name && !/[\\/\x00-\x1f]/.test(name) && !['__proto__','constructor','prototype'].includes(name) && !ignored.test(name)
const pathURL = path => root + path.split('/').map(encodeURIComponent).join('/')
const fail = msg => {throw new Error(msg)}

async function get(url, signal) {
  const r = await fetch(url,{cache:'no-store', credentials:'same-origin',redirect:'error',signal})
  if ([401,403].includes(r.status)) fail('Please sign in to Overleaf and refresh this page.')
  if (!r.ok) fail('Could not read the template (HTTP '+r.status+'). Refresh and try again.')
  return r
}

export async function list(path='',signal) {
  const rows = await (await get(pathURL(path),signal)).json()
  if (!Array.isArray(rows)) fail('Expected a Caddy JSON directory listing.')
  return rows.map(r => ({...r,name:r.name.replace(/\/$/,'')}))
    .filter(r => !r.is_symlink && safe(r.name))
}

export async function inventory(folder,signal) {
  const files=[]
  let total=0, count=0
  async function walk(prefix,depth) {
    if (depth>20 || ++count>500) fail('This template has too many folders.')
    for (const f of await list(folder+'/'+prefix,signal)) {
      if (!prefix && /^(preview\.png|template\.json)$/i.test(f.name)) continue
      const rel=prefix+f.name
      if (f.is_dir) { await walk(rel+'/',depth+1); continue }
      if ((total+=f.size)>maxBytes || files.length>=1000) fail('Folder limit exceeded (50 MiB or 1,000 files).')
      files.push({path:rel, size:f.size, date:f.mod_time})
    }
  }
  await walk('',0)
  if (!files.length) fail('This folder contains no project files.')
  return files.sort((a,b)=>a.path.localeCompare(b.path))
}

export async function preview(path,signal) {
  const r=await get(pathURL(path),signal)
  if (Number(r.headers.get('Content-Length'))>5*1024*1024) return
  const blob=await r.blob()
  if (blob.size>5*1024*1024) return
  const sig=new Uint8Array(await blob.slice(0,8).arrayBuffer())
  if (sig.join(',')==='137,80,78,71,13,10,26,10') return blob.slice(0,blob.size,'image/png')
}

export async function collect(item,signal,progress=()=>{}) {
  if (!item.is_dir) {
    const r=await get(pathURL(item.name),signal)
    if (Number(r.headers.get('Content-Length'))>maxBytes) fail('ZIP exceeds 50 MiB.')
    const zip=await r.blob()
    if (!zip.size || zip.size>maxBytes) fail('ZIP is empty or exceeds 50 MiB.')
    return zip
  }
  const files=await inventory(item.name,signal)
  const data=Object.create(null)
  let index=0,done=0
  async function read() {
    while (index<files.length) {
      const file=files[index++]
      const r=await get(pathURL(item.name+'/'+file.path),signal)
      if (r.headers.has('Content-Length') && Number(r.headers.get('Content-Length'))!==file.size) fail('Template changed. Please retry.')
      const bytes=new Uint8Array(await r.arrayBuffer())
      if (bytes.length!==file.size) fail('Template changed. Please retry.')
      data[file.path]=bytes
      progress('Preparing files ('+(++done)+'/'+files.length+')…')
    }
  }
  await Promise.all(Array.from({length:Math.min(files.length,6)},read))
  if (JSON.stringify(files)!==JSON.stringify(await inventory(item.name,signal))) fail('Template changed during import. Please retry.')
  return data
}

export function compress(data) {
  return new Promise((resolve,reject)=>{
    const worker=new Worker('/templates/zip-worker.js')
    worker.onmessage=({data})=>{
      worker.terminate()
      if (data.error || data.length>maxBytes) reject(new Error(data.error||'ZIP exceeds 50 MiB.'))
      else resolve(new Blob([data],{type:'application/zip'}))
    }
    worker.onerror=()=>{worker.terminate();reject(new Error('Could not load the local ZIP library.'))}
    worker.postMessage(data,Object.values(data).map(bytes=>bytes.buffer))
  })
}

export async function upload(zip,name) {
  const csrf=(await (await get('/dev/csrf')).text()).trim()
  if (!csrf || /[\s<>]/.test(csrf)) fail('Could not read the Overleaf CSRF token. Please sign in again.')
  const headers={'X-CSRF-TOKEN':csrf,Accept:'application/json'}
  const opts={method:'POST',credentials:'same-origin',cache:'no-store',redirect:'error'}
  const form=new FormData()
  form.append('name',name+'.zip')
  form.append('qqfile',zip,name+'.zip')
  const r=await fetch('/project/new/upload',{...opts,headers,body:form})
  if (!r.ok) fail('Overleaf rejected the upload (HTTP '+r.status+'). Check your session and project size.')
  const obj=await r.json()
  if (!obj.success || !/^[0-9a-f]{24}$/i.test(obj.project_id)) fail('Unexpected response. Check Projects before trying again.')
  const path='/project/'+obj.project_id
  // CE can prefer the LaTeX title to the ZIP name. Never retry a successful upload.
  let renamed=false
  try {
    const response=await fetch(path+'/rename',{...opts,headers:{...headers,'Content-Type':'application/json'},body:JSON.stringify({newProjectName:name})})
    renamed=response.ok
  } catch {}
  return {path,renamed}
}
