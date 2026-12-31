async page=>{
 const results={};
 for(const key of ['transition','fx','ink','stickers','looks','eq','motion']){
  let n=await page.evaluate(k=>data[k].length,key);
  const r={errors:[],count:0,blank:[],unique:0};
  const set=new Set();
  for(let i=0;i<n;i+=45){
   const val=await page.evaluate(([key,i])=>{
    const out=[];for(const item of data[key].slice(i,i+45)){
     try{
      const canvas=newCanvas(186,105);drawThumb(canvas,key,item);
      const rgba=canvas.getContext('2d').getImageData(0,0,186,105).data;
      let sum=0,h=1;for(let j=0;j<rgba.length;j+=4){sum+=rgba[j+3];h=Math.imul(h,31)^(rgba[j]+257*rgba[j+1]+65539*rgba[j+2])}
      const err=gl.getError();out.push([item.name,sum,h,err]);
     }catch(e){out.push([item.name,0,null,e.message])}
    }return out
   },[key,i]);
   for(const [name,sum,h,err] of val){r.count++;set.add(h);if(!sum)r.blank.push(name);if(err)r.errors.push([name,err])}
  }
  r.unique=set.size;results[key]=r;
 }
 return results
}
