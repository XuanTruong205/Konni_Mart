// Serve the full Admin portal with the orders screen from the codex integration branch.
import {createServer,normalizePath} from 'vite';
import {readFile,realpath} from 'node:fs/promises';
import {fileURLToPath} from 'node:url';
import {resolve,dirname} from 'node:path';

const root=dirname(dirname(fileURLToPath(import.meta.url)));
const portal=await realpath(process.argv.slice(2).find(arg=>arg!=='--primary') || resolve(root,'../Konni_Mart_antigravity'));
const primary=process.argv.includes('--primary');
process.chdir(portal); // The portal resolves its entry point and env files relative to its working directory.
const orders=normalizePath(resolve(portal,'src/admin/OrdersSection.tsx'));
const hook=normalizePath(resolve(root,'src/useVisibleRefresh.ts'));
const dependencies=await realpath(resolve(portal,'node_modules'));
const server=await createServer({
  root:portal,mode:'admin',cacheDir:resolve(root,'data/vite-cache-orders-'+(primary?'primary':'pilot')),
  resolve:{dedupe:['react','react-dom']},
  define:{'import.meta.env.VITE_API_URL':JSON.stringify('')},
  plugins:[{
    name:'pilot-orders-screen',enforce:'pre',
    resolveId(id,importer){if(importer===orders&&id==='../useVisibleRefresh')return hook;},
    async load(id){
      if(id===orders)return readFile(resolve(root,'src/admin/OrdersSection.tsx'),'utf8');
    },
  }],
  server:{host:'127.0.0.1',port:primary?5174:5183,strictPort:true,
    fs:{allow:[portal,dependencies,hook,resolve(root,'data/vite-cache-orders-'+(primary?'primary':'pilot'))]},proxy:{'/api':primary?'http://127.0.0.1:3001':'http://127.0.0.1:3004'}},
});
await server.listen();
server.printUrls();
