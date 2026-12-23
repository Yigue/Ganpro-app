import {testSyncConnection} from '@features/settings/testConnection';
afterEach(()=>jest.restoreAllMocks());
it('never exposes a network failure containing a credential or database message',async()=>{
 const log=jest.spyOn(console,'error').mockImplementation(()=>undefined);
 jest.spyOn(global,'fetch').mockRejectedValue(new Error('postgres://private:secret@host/token'));
 const result=await testSyncConnection('https://device.invalid/api/k/private');
 expect(result.ok).toBe(false);expect(result.error).toContain('Referencia');
 expect(JSON.stringify(result)).not.toContain('postgres');expect(JSON.stringify(log.mock.calls)).not.toContain('secret');
});
it('rejects a 200 response from a wrong URL without claiming a working connection',async()=>{
 jest.spyOn(console,'error').mockImplementation(()=>undefined);
 jest.spyOn(global,'fetch').mockResolvedValue({ok:true,json:async()=>({})} as Response);
 expect((await testSyncConnection('https://device.invalid')).ok).toBe(false);
});
