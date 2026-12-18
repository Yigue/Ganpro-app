export type Point=[number,number];
export interface Polygon{type:'Polygon';coordinates:[Point[]]}
export function isPoint(value:unknown):value is Point {
 return Array.isArray(value)&&value.length===2&&typeof value[0]==='number'&&typeof value[1]==='number'
  &&Number.isFinite(value[0])&&Number.isFinite(value[1])&&Math.abs(value[0])<=180&&Math.abs(value[1])<=85;
}
export function readPolygon(input:unknown):Polygon|null{
 let value=input;
 if(value&&typeof value==='object'&&'type' in value){
  if(value.type==='Feature'&&'geometry' in value)value=value.geometry;
  else if(value.type==='FeatureCollection'&&'features' in value&&Array.isArray(value.features)&&value.features.length===1){
   const feature:unknown=value.features[0];
   if(feature&&typeof feature==='object'&&'geometry' in feature)value=feature.geometry;
  }
 }
 if(!value||typeof value!=='object'||!('type' in value)||value.type!=='Polygon'||!('coordinates' in value))return null;
 const coordinates=value.coordinates;
 if(!Array.isArray(coordinates)||coordinates.length!==1)return null;
 const ring:unknown=coordinates[0];
 if(!Array.isArray(ring)||ring.length<4||ring.length>501||!ring.every(isPoint))return null;
 const first=ring[0],last=ring[ring.length-1];
 if(first[0]!==last[0]||first[1]!==last[1]||new Set(ring.map(point=>point.join(','))).size<3)return null;
 return {type:'Polygon',coordinates:[ring]};
}
