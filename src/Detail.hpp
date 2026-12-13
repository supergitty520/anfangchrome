// AnfangChrome 2.4. The measured curve is in encoded P3 on the cube diagonal.
#pragma once
namespace fp {
struct Detail {
    V neutral[41];
    float sigma, fraction[12];
    bool sensitive=false;
    V step[3][44]{};
    Detail(NSString *dir,NSString *key,NSString *spatial) {
        NSString *base=spatial?[spatial stringByDeletingPathExtension]:
            [[dir stringByAppendingPathComponent:@"Profiles"] stringByAppendingPathComponent:key];
        NSData *data=[NSData dataWithContentsOfFile:[base stringByAppendingPathExtension:@"fpt"]];
        sensitive=data.length==20+532*4;
        int count=sensitive?532:136;
        require(data && data.length==20+4*count,"Missing or incomplete tone and grain profile");
        const auto *p=(const unsigned char*)data.bytes;
        uint32_t length,crc;
        memcpy(&length,p+12,4);memcpy(&crc,p+16,4);
        auto name=base.lastPathComponent;
        auto start=crc32(0,(const Bytef*)name.UTF8String,(uInt)[name lengthOfBytesUsingEncoding:NSUTF8StringEncoding]);
        require(!memcmp(p,"FPTONE24",8)&&!memcmp(p+8,key.UTF8String,4)&&length==count&&crc32(start,p+20,count*4)==crc,"Damaged tone and grain profile");
        memcpy(neutral,p+20,sizeof(neutral));memcpy(&sigma,p+20+123*4,4);
        memcpy(fraction,p+20+124*4,sizeof(fraction));
        if(sensitive){
            memcpy(step,p+20+136*4,sizeof(step));
            for(auto &line:step)for(auto &v:line)for(float f:v)require(std::abs(f)<256,"Invalid exposure response");
        }
        for(int i=0;i<=40;i++)for(int c=0;c<3;c++) {
            float x=neutral[i][c];
            require(x>=0 && x<=1 && (!i||x>neutral[i-1][c]),"Invalid tone curve");
        }
        require(sigma>.3f&&sigma<2,"Invalid fine grain radius");
        for(float f:fraction)require(f>=0 && f<=.25f,"Invalid grain mixture");
    }
    void apply(Cube &cube,bool measured) const {
        constexpr int n=Cube::L;
        static_assert(n==49 && sizeof(neutral)==123*4);
        V delta[n],prev{};
        for(int i=0;i<n;i++){
            const V &v=cube.table[i*(n*n+n+1)];
            float x=i/40.f,u=Correction::enc(x*x);
            for(int c=0;c<3;c++){
                float t=Correction::enc(v[c]),q=t;
                if(i<=40){
                    if(measured)q=neutral[i][c];
                    else {
                        // Keep the estimated medium/stop, lifting only collapsed intervals.
                        float b=std::max(prev[c],std::min(1.f-.016f,t-.016f*u));
                        prev[c]=b;q=b+.016f*u;
                    }
                } else q=std::max(Correction::enc(cube.table[40*(n*n+n+1)][c])+delta[40][c],t);
                delta[i][c]=q-t;
            }
        }
        // Share the correction with near-neutrals, and taper to the unchanged
        // chromatic transform. Never replace a push/pull estimate by a base curve.
        for(int b=0;b<n;b++)for(int g=std::max(0,b-6);g<=std::min(n-1,b+6);g++)
        for(int r=std::max(0,std::max(g,b)-6);r<=std::min(n-1,std::min(g,b)+6);r++){
            int span=std::max({r,g,b})-std::min({r,g,b});
            float u=span/6.f,w=1-u*u*(3-2*u);
            float a=.229f*r+.692f*g+.079f*b;
            int i=std::min(n-2,(int)a);
            V change=mix(delta[i],delta[i+1],a-i);
            V &p=cube.table[(b*n+g)*n+r];
            for(int c=0;c<3;c++)p[c]=Correction::dec(std::clamp(Correction::enc(p[c])+w*change[c],0.f,1.f));
        }
    }
};
}
