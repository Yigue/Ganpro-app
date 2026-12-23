import {z} from 'zod';
import {readPolygon,isPoint,type Polygon,type Point} from '../../../src/shared/utils/paddockGeometry';
export type {Polygon,Point} from '../../../src/shared/utils/paddockGeometry';
export const pointSchema=z.tuple([z.number(),z.number()]).refine(isPoint);
export const polygonSchema=z.unknown().transform((value,context):Polygon=>{
 const polygon=readPolygon(value);
 if(!polygon||!value||typeof value!=='object'||!('type' in value)||value.type!=='Polygon'){
  context.addIssue({code:'custom',message:'Dibujá un polígono cerrado válido.'});return z.NEVER;
 }
 return polygon;
});
export function closePolygon(points:Point[]):Polygon{return {type:'Polygon',coordinates:[[...points,...(points.length?[points[0]]:[])]]};}
/** Preview only. The RPC computes the authoritative spherical area and perimeter. */
export function previewHectares(points:Point[]):number{
 const ring=closePolygon(points).coordinates[0];const rad=(n:number)=>n*Math.PI/180;
 let sum=0;for(let i=0;i<ring.length-1;i++)sum+=rad(ring[i+1][0]-ring[i][0])*(2+Math.sin(rad(ring[i][1]))+Math.sin(rad(ring[i+1][1])));
 return Math.abs(sum*6371008.8**2/2)/10000;
}
export function readGeometry(raw:string|null):{geometry:Polygon|null;invalid:boolean}{
 if(!raw)return {geometry:null,invalid:false};
 try {const geometry=readPolygon(JSON.parse(raw));return {geometry,invalid:geometry==null};}
 catch {return {geometry:null,invalid:true};}
}
