// Only loaded for unpacked templates. fflate 0.8.4, MIT, see fflate-LICENSE.txt.
importScripts('/templates/fflate-0.8.4.js')
self.onmessage = ({data}) => {
  try {
    const zip=fflate.zipSync(data,{level:5})
    self.postMessage(zip,[zip.buffer])
  } catch {
    self.postMessage({error:'Unable to compress this folder.'})
  }
}
