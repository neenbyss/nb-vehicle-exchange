import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile,readdir,stat} from 'node:fs/promises';
import {lua,lauxlib,to_luastring,to_jsstring} from 'fengari';
const SKIP=new Set(['node_modules','releases','test-results','odd','tests','scripts','tools']);
async function walk(dir){let files=[];for(const e of await readdir(dir,{withFileTypes:true})){if(SKIP.has(e.name)||e.name.startsWith('.'))continue;const path=dir==='.'?e.name:dir+'/'+e.name;if(e.isDirectory())files.push(...await walk(path));else files.push(path);}return files;}
test('all Lua source compiles',async()=>{for(const path of (await walk('.')).filter(p=>p.endsWith('.lua'))){const L=lauxlib.luaL_newstate();try{const result=lauxlib.luaL_loadstring(L,to_luastring(await readFile(path,'utf8')));assert.equal(result,lua.LUA_OK,path+': '+(result?to_jsstring(lua.lua_tostring(L,-1)):''));}finally{lua.lua_close(L);}}});
test('manifest lists every core Lua file exactly once and only existing files',async()=>{
 const manifest=await readFile('fxmanifest.lua','utf8');const listed=[];
 for(const key of ['shared_scripts','client_scripts','server_scripts']){const block=manifest.match(new RegExp(key+' \\{([\\s\\S]*?)\\}'))?.[1]||'';for(const [,p] of block.matchAll(/'([^']+)'/g)){if(p.startsWith('@'))continue;if(p.includes('*')){assert.match(p,/^custom\/[a-z_-]+\/(client|server)\/\*\.lua$/,p);const dir=p.slice(0,p.lastIndexOf('/'));for(const f of await readdir(dir))if(f.endsWith('.lua'))listed.push(dir+'/'+f);}else{assert.ok((await stat(p)).isFile(),p);listed.push(p);}}}
 assert.equal(new Set(listed).size,listed.length);
 for(const path of (await walk('.')).filter(p=>p.endsWith('.lua')&&/^(client|server|shared|config|custom)\//.test(p)))assert.ok(listed.includes(path),'not listed: '+path);
});
