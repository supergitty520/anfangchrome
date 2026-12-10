// Measured residuals in encoded Display P3. Default and generic media keep
// their old IDs. New print media are explicit opt-ins to the matched engine.
#pragma once
namespace fp {
struct Process {
    NSString *spatial=nil;
    float grainStop=0;
    void apply(Correction &fit,NSString *dir,NSString *key,const string &paper,
               bool standard,int stop) {
        bool named=paper.rfind("fp_",0)==0;
        grainStop=stop;
        if(!stop&&!named)return;
        NSString *folder=[dir stringByAppendingPathComponent:@"Process"];
        NSData *file=[NSData dataWithContentsOfFile:[folder stringByAppendingPathComponent:[key stringByAppendingString:@".fpd"]]];
        require(file && file.length>=24,"Missing process profile");
        const auto *p=(const unsigned char *)file.bytes;
        uint32_t sz,crc;uint16_t count;
        memcpy(&sz,p+12,4);memcpy(&crc,p+16,4);memcpy(&count,p+22,2);
        constexpr size_t stride=4+sizeof(fit.coef);
        require(!memcmp(p,"FPPROC01",8)&&!memcmp(p+8,key.UTF8String,4)&&
                sz==4+count*stride&&file.length==20+sz&&crc32(0,p+20,sz)==crc,"Damaged process profile");
        string base((const char*)p+20,2);
        string medium=named?paper.substr(3):base;
        require(medium.size()==2&&medium.find_first_not_of("abcdefghijklmnopqrstuvwxyz")==string::npos,"Invalid print medium");
        auto lookup=[&](const string &m,int n)->const unsigned char*{
            for(unsigned i=0;i<count;i++){
                const auto *r=p+24+i*stride;
                if(!memcmp(r,m.data(),2)&&(int8_t)r[2]==n)return r;
            }
            return nullptr;
        };
        auto add=[&](const unsigned char *record,float weight){
            require(record,"No calibration for print medium");
            float vals[512*3];memcpy(vals,record+4,sizeof(vals));
            int j=0;
            for(auto &rows:fit.coef)for(auto &row:rows)for(auto &v:row)for(float &f:v){
                require(std::abs(vals[j])<1.5f,"Invalid process coefficient");
                f+=vals[j++]*weight;
            }
        };
        const auto *r=lookup(medium,stop);
        if(r&&(named||standard)&&r[3]){
            add(r,1);grainStop=0;
            spatial=[folder stringByAppendingPathComponent:[NSString stringWithFormat:@"%@-%s-%d.fps",key,medium.c_str(),stop]];
            return;
        }
        if(medium!=base)add(lookup(medium,0),1);
        if(stop){
            int bounded=std::clamp(stop,-2,2);
            add(lookup(base,bounded),bounded==stop?1.f:1.35f);
        }
    }
};
}
