// Regularized corrections to AnfangChrome's own optical model in encoded P3.
// Profiles contain only fitted residual coefficients. No reference images.
#pragma once
#include <zlib.h>
namespace fp {
struct Correction {
    V coef[8][8][8];
    explicit Correction(NSString *directory,NSString *key) {
        require([key lengthOfBytesUsingEncoding:NSUTF8StringEncoding]==4 &&
                [key rangeOfCharacterFromSet:NSCharacterSet.alphanumericCharacterSet.invertedSet].location==NSNotFound,"Invalid calibration id");
        NSString *path=[[directory stringByAppendingPathComponent:@"Profiles"] stringByAppendingPathComponent:[key stringByAppendingString:@".fpc"]];
        NSData *data=[NSData dataWithContentsOfFile:path];
        require(data && data.length==20+sizeof(coef),"Missing or incomplete calibration profile");
        auto p=(const unsigned char *)data.bytes;uint32_t k,crc;
        memcpy(&k,p+12,4);memcpy(&crc,p+16,4);
        require(!memcmp(p,"FPDELTA1",8)&&!memcmp(p+8,key.UTF8String,4)&&k==8&&crc32(0,p+20,sizeof(coef))==crc,"Damaged calibration profile");
        memcpy(coef,p+20,sizeof(coef));
        for(auto &rows:coef)for(auto &row:rows)for(auto &v:row)for(float f:v)require(std::abs(f)<1.5f,"Invalid calibration coefficient");
    }
    static float enc(float v) {return v<=.0031308f?12.92f*v:1.055f*std::pow(v,1.f/2.4f)-.055f;}
    static float dec(float v) {return v<=.04045f?v/12.92f:std::pow((v+.055f)/1.055f,2.4f);}
    struct Axis {
        int i[4];float w[4];
        explicit Axis(float x) {
            float q=std::clamp(x,0.f,1.f)*7;
            int b=std::min(6,(int)q);float t=q-b;
            for(int a=0;a<4;a++)i[a]=std::clamp(b+a-1,0,7);
            w[0]=-.5f*t*(1-t)*(1-t); w[1]=1-2.5f*t*t+1.5f*t*t*t;
            w[2]=.5f*t+2*t*t-1.5f*t*t*t; w[3]=-.5f*t*t*(1-t);
        }
    };
    V delta(V v) const {
        Axis r(enc(v[0])),g(enc(v[1])),b(enc(v[2]));V sum{};
        for(int i=0;i<4;i++)for(int j=0;j<4;j++)for(int k=0;k<4;k++) {
            float weight=r.w[i]*g.w[j]*b.w[k];
            const V &cc=coef[r.i[i]][g.i[j]][b.i[k]];
            for(int c=0;c<3;c++)sum[c]+=cc[c]*weight;
        }
        return sum;
    }
    V adjust(V input,V output,float amount,float tint) const {
        // AnfangChrome input is linear P3. The chart coordinates are encoded sRGB.
        constexpr M toSRGB={V{1.22494018f,-.22494018f,0},V{-.04205695f,1.04205695f,0},V{-.01963755f,-.07863605f,1.09827360f}};
        V x=prod(toSRGB,input);
        float outside=0;
        for(float a:x)outside=std::max(outside,std::max(-a,a-1));
        // Avoid extending an sRGB fit deep into unmeasured wide-gamut colours.
        amount/=1+12*outside*outside;
        V change=delta(x);
        float shift=tint*(.25f+.75f*std::sqrt(std::max(0.f,luma(output))));
        output[0]*=1+shift;output[2]*=1-shift;
        for(int k=0;k<3;k++)output[k]=dec(std::clamp(enc(output[k])+change[k]*amount,0.f,1.f));
        return output;
    }
    void apply(Cube &cube,float amount,float tint) const {
        constexpr int n=Cube::L;
        auto *dst=cube.table.data();auto *corr=this;
        dispatch_apply(n,dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^(size_t z) {
            auto axis=[](int i){float x=i*(1.2f/(n-1));return x*x;};
            for(int y=0;y<n;y++)for(int x=0;x<n;x++) {
                V &p=dst[(z*n+y)*n+x];
                p=corr->adjust({axis(x),axis(y),axis((int)z)},p,amount,tint);
            }
        });
        // Prevent local sign reversals in the neutral scale caused by noise
        // near the ends of the fitted curves. Tetrahedra share this diagonal.
        V prev{};
        for(int i=0;i<n;i++){
            V &v=dst[i*(n*n+n+1)];
            for(int c=0;c<3;c++)v[c]=std::max(v[c],prev[c]);
            prev=v;
        }
    }
};
}
