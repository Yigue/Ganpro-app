import {it,expect} from 'vitest';
import {recipeSelection} from './recipe-selection';
it('keeps the selected recipe revision intact and rejects malformed or missing revisions',()=>{
 expect(recipeSelection.parse('{"id":"recipe","version":3}')).toEqual({id:'recipe',version:3});
 for(const value of ['invalid','{"id":"recipe"}','{"id":"recipe","version":-1}','{"id":"recipe","version":"3"}']) expect(recipeSelection.safeParse(value).success).toBe(false);
});
