'use client';
import {useState} from 'react';
import {Select} from '@/components/ui/input';
import type {Racion} from '@/lib/db/types';
/** Keep the shown revision until this form unmounts; background refresh cannot bless a different formula. */
export function RecipeSelect({raciones,id}: {raciones: Racion[];id?:string}) {
  const [choices] = useState(() => raciones.filter(row=>row.formula_version!=null)
    .map(row=>({id:row.id,version:row.formula_version,nombre:row.nombre})));
  return <Select id={id} name="formula" required defaultValue="">
    <option value="" disabled>Seleccioná una fórmula actual</option>
    {choices.map(row=><option key={row.id} value={JSON.stringify({id:row.id,version:row.version})}>{row.nombre}</option>)}
  </Select>;
}
