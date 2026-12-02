/* avp_dump - linked against the reference PC port's objects (in place of its pc_main): writes what the 32X
 * renderer test needs from the user's AVP.jag into <out>/ - the 74 decoded panels (RGB), the wall/flat -> panel
 * tables per level, the 15 mazes.  The output is game data: it stays in the work folder. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "avp_types.h"
#include "jaguar/avp_rom.h"
#include "avp_resources.h"
#include "jaguar/avp_gpu/bridge.h"
int avp_resources_file_payload(const AvpRomImage *rom,unsigned index,char tag[5],const u8 **payload,size_t *size);
int avp_resources_decode_file(const AvpRomImage *rom,unsigned index,char tag[5],u8 **data,size_t *size);
unsigned avp_gpu_flat_texture_rotation(unsigned level,u8 flat);

int main(int argc,char**argv){
    if(argc<3){fprintf(stderr,"avp_dump AVP.jag outdir\n");return 1;}
    FILE*f=fopen(argv[1],"rb"); if(!f)return 1;
    AvpRomImage rom; memset(&rom,0,sizeof rom); rom.data=malloc(4u<<20); rom.size=fread(rom.data,1,4u<<20,f); fclose(f);
    rom.exact_retail_sha256=1;
    char p[512]; unsigned i,lv;
    for(i=0;i<74u;i++){
        char tag[5]; const u8*pl=NULL; size_t n=0; AvpGpuRgbImage im; memset(&im,0,sizeof im);
        if(!avp_resources_file_payload(&rom,i,tag,&pl,&n)||tag[0]!='J'||tag[1]!='P'){continue;}
        int q=(tag[2]-'0')*10+(tag[3]-'0');
        if(!avp_gpu_decode_jagpeg(pl,n,q,1,&im)){fprintf(stderr,"panel %u: no\n",i);continue;}
        snprintf(p,sizeof p,"%s/panel%02u.rgb",argv[2],i); f=fopen(p,"wb");
        int wh[2]={im.width,im.height}; fwrite(wh,4,2,f); fwrite(im.rgb,1,(size_t)im.width*im.height*3,f); fclose(f);
        printf("panel %u %dx%d\n",i,im.width,im.height);
    }
    for(i=0;i<240u;i++){
        char tag[5]; u8*d=NULL; size_t n=0;
        if(!avp_resources_decode_file(&rom,i,tag,&d,&n))continue;
        snprintf(p,sizeof p,"%s/file%03u.%c%c%c%c",argv[2],i,tag[0],tag[1],tag[2],tag[3]); f=fopen(p,"wb"); fwrite(d,1,n,f); fclose(f); free(d);
    }
    snprintf(p,sizeof p,"%s/tables.txt",argv[2]); f=fopen(p,"w");
    for(lv=1;lv<=15;lv++){
        for(i=1;i<256;i++){unsigned fid; if(avp_gpu_wall_texture_file(lv,(u8)i,&fid))fprintf(f,"wall %u %u %u\n",lv,i,fid);}
        for(i=1;i<256;i++){unsigned fid; if(avp_gpu_flat_texture_file(lv,(u8)i,&fid))fprintf(f,"flat %u %u %u %u\n",lv,i,fid,avp_gpu_flat_texture_rotation(lv,(u8)i));}
    }
    fclose(f);
    return 0;
}
