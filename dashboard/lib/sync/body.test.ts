import {it,expect} from 'vitest';
import {readSyncBody,SyncBodyTooLarge} from './body';
it('validates JSON before delivering a command envelope',async()=>{
 expect(await readSyncBody(new Request('https://example.org',{method:'POST',body:'{"name":"stock.save"}'}))).toEqual({name:'stock.save'});
 await expect(readSyncBody(new Request('https://example.org',{method:'POST',body:'[]'}))).rejects.toThrow('VALIDATION');
});
it('bounds the streamed request body even without content length',async()=>{
 await expect(readSyncBody(new Request('https://example.org',{method:'POST',body:'{"payload":"too large"}'}),10)).rejects.toBeInstanceOf(SyncBodyTooLarge);
});
