// AnfangChrome 2.4. Measured noise covariance and edge response, sRGB code units.
// Random fields live in master coordinates, including for 1:1 cropped proofs.
#pragma once
namespace fp {
static constexpr int radii[]={1,3,7,13,23,36,54};
inline int radiusFor(int r,int side,float scale) {
    return std::clamp((int)std::lround(r*side*(scale/2880.f)),1,192);
}
struct Spatial {
    float sigma;
    float coarse[12];
    int countPSF=7;
    M root[12];             // symmetric RGB covariance square roots
    V response[3][7];       // background, PSF, channel
    Lut enc,dec;
    vector<uint8_t> light,spread[7];
    vector<float> local;
    V contrast[3][256];
    float kernel[7],grainGain,haloGain;
    Spatial(NSString *dir,NSString *key,float grain,float halo,float push,const Stock &s,
            const Geometry &g,Pixel *data,size_t w,size_t h,NSString *measured,const Detail &detail) {
        NSString *path=measured?:[[dir stringByAppendingPathComponent:@"Profiles"] stringByAppendingPathComponent:[key stringByAppendingString:@".fps"]];
        NSData *buf=[NSData dataWithContentsOfFile:path];
        constexpr int count=172;
        require(buf && buf.length==20+count*4,"Missing or incomplete spatial profile");
        auto p=(const unsigned char *)buf.bytes;uint32_t length,crc;
        memcpy(&length,p+12,4);memcpy(&crc,p+16,4);
        bool legacy=!memcmp(p,"FPSPACEB",8);
        countPSF=legacy?4:7;
        require((legacy||!memcmp(p,"FPSPACE2",8))&&!memcmp(p+8,key.UTF8String,4)&&length==count&&crc32(0,p+20,count*4)==crc,"Damaged spatial profile");
        float a[count];memcpy(a,p+20,sizeof(a));
        for(int i=0;i<count;i++)require(std::abs(a[i])<(i<109?32.f:271.f),"Invalid texture parameter");
        sigma=a[0];require(sigma>.3f&&sigma<2,"Invalid grain radius");
        memcpy(root,a+1,sizeof(root));memcpy(response,a+109,sizeof(response));
        // Keep channel differences intact. Estimate the standard deviation
        // of (R+G+B)/3 from the measured covariance factor.
        sigma=.70f*sigma+.30f*detail.sigma;
        for(int j=0;j<12;j++){
            V u;
            for(int c=0;c<3;c++)u[c]=root[j][0][c]+root[j][1][c]+root[j][2][c];
            coarse[j]=std::sqrt(dot(u,u)*detail.fraction[j]*2.f)/3.f;
        }
        for(int i=0;i<=4096;i++){
            enc[i]=Correction::enc(i/4096.f); dec[i]=Correction::dec(i/4096.f);
        }
        float ss=std::max(.20f,sigma*g.scale),norm=0;
        for(int j=-3;j<=3;j++){float k=std::exp(-.5f*j*j/(ss*ss));kernel[j+3]=k;norm+=k*k;}
        for(auto &k:kernel)k/=std::sqrt(norm);
        grainGain=grain*100/std::max(1.f,s.granularity)*(1+.12f*push)*std::min(1.f,2.0f*g.scale);
        haloGain=halo*100/std::max(1.f,s.halation);
        if(haloGain>1)haloGain=std::sqrt(haloGain);
        if(halo>0) {
            if(detail.sensitive){
                // Map local coloured illumination to the measured white-step
                // response. This prevents a red source being treated as black
                // just because its photometric luminance is below threshold.
                Lut donor;
                for(int i=0;i<=4096;i++)
                    donor[i]=std::pow(std::max(0.f,(enc[i]-.08f)/.92f),1.65f);
                constexpr M toS={V{1.22494018f,-.22494018f,0},V{-.04205695f,1.04205695f,0},V{-.01963755f,-.07863605f,1.09827360f}};
                vector<float> sensitive(w*h);local.resize(w*h);
                for(size_t i=0;i<w*h;i++){
                    V v=prod(toS,{data[i][0],data[i][1],data[i][2]});
                    sensitive[i]=.75f*sample(donor,v[0])+.05f*sample(donor,v[1])+.20f*sample(donor,v[2]);
                }
                int r=std::min(radiusFor(49,std::max(g.w,g.h),g.scale),(int)((std::min(w,h)-1)/2));
                vImage_Buffer input={sensitive.data(),h,w,w*sizeof(float)},dst={local.data(),h,w,w*sizeof(float)};
                vector<float> filter(2*r+1);
                for(int k=-r;k<=r;k++)filter[k+r]=(r+1-std::abs(k))/float((r+1)*(r+1));
                if(r>0)require(vImageSepConvolve_PlanarF(&input,&dst,nullptr,0,0,filter.data(),2*r+1,filter.data(),2*r+1,0,0,kvImageEdgeExtend)==kvImageNoError,"Local exposure filter failed");
                for(size_t i=0;i<w*h;i++)
                    local[i]=255*std::clamp((local[i]-sensitive[i])/std::max(.02f,1-sensitive[i]),0.f,1.f);
                for(int a=0;a<3;a++)for(int i=0;i<256;i++){
                    float x=std::clamp(49.5f-std::sqrt(2.f*50*50*i/255+.25f),0.f,43.f);
                    int j=std::min(42,(int)x);
                    contrast[a][i]=mix(detail.step[a][j],detail.step[a][j+1],x-j);
                }
            }
            light.resize(w*h);
            for(size_t i=0;i<w*h;i++){
                float t=std::clamp((luminance(data[i])-.48f)/.52f,0.f,1.f);
                light[i]=(uint8_t)std::lround(255*t*t*(3-2*t));
            }
            constexpr int previous[]={1,5,16,50};
            for(int j=0;j<countPSF;j++){
                int radius=std::min(radiusFor(legacy?previous[j]:radii[j],std::max(g.w,g.h),g.scale),(int)((std::min(w,h)-1)/2));
                spread[j].resize(w*h);
                if(radius==0)continue;
                vImage_Buffer input={light.data(),h,w,w},dst={spread[j].data(),h,w,w};
                unsigned size=radius*2+1;
                require(vImageTentConvolve_Planar8(&input,&dst,nullptr,0,0,size,size,0,kvImageEdgeExtend)==kvImageNoError,"Spatial halo failed");
            }
        }
    }
    // A second, independent field defined over master-image coordinates.
    // Normalize interpolated weights so variance does not follow a visible grid.
    static float cloud(uint32_t seed,int gx,int gy) {
        float x=gx/18.f,y=gy/18.f;
        int i=(int)std::floor(x),j=(int)std::floor(y);
        float u=x-i,v=y-j;
        float a=(1-u)*noise(seed,i,j)+u*noise(seed,i+1,j);
        float b=(1-u)*noise(seed,i,j+1)+u*noise(seed,i+1,j+1);
        return ((1-v)*a+v*b)*1.7320508f/std::sqrt(((1-u)*(1-u)+u*u)*((1-v)*(1-v)+v*v));
    }
    V amount(float x,size_t i,V z,float wide) const {
        V d{};
        if(grainGain>0) {
            constexpr float knots[]={7,25,43,61,79,99,119,141,165,192,225,255};
            int j=0;while(j<10 && x>knots[j+1])j++;
            float t=std::clamp((x-knots[j])/(knots[j+1]-knots[j]),0.f,1.f);
            d=mix(prod(root[j],z),prod(root[j+1],z),t);
            float density=wide*(coarse[j]+t*(coarse[j+1]-coarse[j]));
            for(auto &q:d)q=(q+density)*grainGain;
        }
        if(haloGain>0 && x<215){
            V base=d;
            int j=x<52?0:1;
            float t=std::clamp(j?(x-52)/44:(x-18)/34,0.f,1.f);
            float f=haloGain*std::min(1.f,(215-x)/119.f)/255;
            for(int k=0;k<countPSF;k++){
                float energy=std::max(0,(int)spread[k][i]-light[i])*f;
                if(energy>0) {
                    V v=mix(response[j][k],response[j+1][k],t);
                    for(int c=0;c<3;c++)d[c]+=energy*v[c];
                }
            }
            if(!local.empty() && x<145){
                int q=std::min(254,(int)local[i]);
                V shift=mix(mix(contrast[j][q],contrast[j+1][q],t),
                            mix(contrast[j][q+1],contrast[j+1][q+1],t),local[i]-q);
                float w=std::clamp((145-x)/49.f,0.f,1.f);
                for(int c=0;c<3;c++)d[c]+=w*(base[c]+shift[c]*haloGain-d[c]);
            }
        }
        return d;
    }
    V apply(V color,float tone,size_t i,V z,float wide) const {
        constexpr M toS={V{1.22494018f,-.22494018f,0},V{-.04205695f,1.04205695f,0},V{-.01963755f,-.07863605f,1.09827360f}};
        constexpr M toP={V{.822462f,.177538f,0},V{.033194f,.966806f,0},V{.017083f,.072397f,.91052f}};
        V d=amount(255*sample(enc,tone),i,z,wide);
        V v=prod(toS,color);
        for(int c=0;c<3;c++){
            float t=std::clamp(v[c],0.f,1.f);
            v[c]=sample(dec,sample(enc,t)+d[c]/255)-t;
        }
        V delta=prod(toP,v);
        for(int c=0;c<3;c++)color[c]=std::clamp(color[c]+delta[c],0.f,1.f);
        return color;
    }
    void run(const Cube *cube,Pixel *data,size_t w,size_t h,Geometry g,uint32_t seed,const ShadowTexture &shadow) const {
        // Striped separable convolution bounds scratch memory independently
        // of total image height. Analytic padding avoids seams at crop borders.
        auto *self=this;
        dispatch_apply((h+31)/32,dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^(size_t strip) {
            int y0=(int)strip*32,rows=std::min(32,(int)h-y0);
            vector<V> band,white;
            if(self->grainGain>0){
                band.resize((rows+6)*w);white.resize(w+6);
                for(int y=0;y<rows+6;y++){
                    int gy=g.h-1-g.originY-(int)std::floor(((int)h-1-y0-y+3)/g.scale);
                    for(int x=0;x<(int)w+6;x++){
                        int gx=g.originX+(int)std::floor((x-3)/g.scale);
                        for(int c=0;c<3;c++)white[x][c]=1.7320508f*noise(seed^(0x9368e53du*(c+1)),gx,gy);
                    }
                    for(size_t x=0;x<w;x++){
                        V v{};
                        for(int j=0;j<7;j++)for(int c=0;c<3;c++)v[c]+=self->kernel[j]*white[x+j][c];
                        band[y*w+x]=v;
                    }
                }
            }
            for(int y=0;y<rows;y++)for(size_t x=0;x<w;x++){
                size_t i=(y0+y)*w+x;
                auto &v=data[i];V z{};
                if(self->grainGain>0)for(int j=0;j<7;j++)for(int c=0;c<3;c++)z[c]+=self->kernel[j]*band[(y+j)*w+x][c];
                float wide=0;
                if(self->grainGain>0){
                    int gx=g.originX+(int)std::floor(x/g.scale);
                    int gy=g.h-1-g.originY-(int)std::floor(((int)h-1-y0-y)/g.scale);
                    // Counterbalance the long field's near-unity one-pixel
                    // correlation with an independent fine density component.
                    wide=cloud(seed^0xf2d32bd1u,gx,gy)+.42f*1.7320508f*noise(seed^0x46a9cbe7u,gx,gy);
                }
                V out=self->apply(shadow.apply(cube->lookup({v[0],v[1],v[2]}),i),luminance(v),i,z,wide);
                v={out[0],out[1],out[2],1};
            }
        });
    }
};
}
