import {parseDecimal,positiveWeight} from '../numericInput';
it('preserves local decimal values without truncating mixed or invalid input',()=>{
 expect(parseDecimal('12,50')).toBe(12.5);
 expect(parseDecimal('12.50')).toBe(12.5);
 expect(parseDecimal('12abc')).toBeNull();
 expect(parseDecimal('1.200,50')).toBeNull();
 expect(positiveWeight('0')).toBeNull();
 expect(positiveWeight('-5')).toBeNull();
 expect(positiveWeight('320,5')).toBe(320.5);
});
