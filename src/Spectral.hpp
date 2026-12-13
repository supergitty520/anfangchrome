// AnfangChrome's independent model. The atlas contains CIE-derived colour data,
// not stock scans. All emulsion, dye, grain and print parameters are authored.
#pragma once
namespace fp {
using V = array<float,3>;
using M = array<V,3>;
constexpr int W=81, N=65;
using Wave = array<float,W>;
inline float dot(V a,V b) {return a[0]*b[0]+a[1]*b[1]+a[2]*b[2];}
inline V prod(const M &a,V b) {return {dot(a[0],b),dot(a[1],b),dot(a[2],b)};}
inline V cross(V a,V b) {
    return {a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]};
}
inline M inverse(const M &a) {
    M q={cross(a[1],a[2]),cross(a[2],a[0]),cross(a[0],a[1])},b;
    float det=dot(a[0],q[0]);
    require(std::abs(det)>0.001f,"Invalid spectral calibration");
    for(int i=0;i<3;i++) for(int j=0;j<3;j++) b[i][j]=q[j][i]/det;
    return b;
}
inline float bell(float x,float center,float width) {
    float u=(x-center)/width;return std::exp(-.5f*u*u);
}
inline V mix(V a,V b,float t) {
    for(int i=0;i<3;i++) a[i]+=t*(b[i]-a[i]);
    return a;
}
inline float luma(V a) {return dot(a,{.228975f,.691739f,.079286f});}
inline V neutral(float v) {return {v,v,v};}
inline V compress(V a) {
    // Preserve the neutral axis when a saturated colour falls outside P3.
    float y=std::clamp(luma(a),0.f,1.f), peak=0;
    for(float x:a) peak=std::max(peak,x>y?(x-y)/std::max(1-y,1e-7f):(y-x)/std::max(y,1e-7f));
    if(peak<=.88f)return a;
    float excess=peak-.88f;
    float safe=.88f+.12f*excess/std::sqrt(.0144f+excess*excess);
    return mix(neutral(y),a,safe/peak);
}
struct Atlas {
    Wave light;
    array<Wave,3> view;
    vector<Wave> spectra;
    explicit Atlas(NSString *dir) {
        NSString *path=[dir stringByAppendingPathComponent:@"Spectra.fp81"];
        NSData *raw=[NSData dataWithContentsOfFile:path options:NSDataReadingMappedIfSafe error:nil];
        constexpr size_t count=3*N*N;
        static_assert(sizeof(Wave)==W*4);
        require(raw && raw.length==16+(count+4)*sizeof(Wave),"Missing or incomplete Spectra.fp81");
        auto p=(const unsigned char*)raw.bytes;
        uint32_t dims[2]; memcpy(dims,p+8,8);
        require(!memcmp(p,"FPSPEC01",8) && dims[0]==N && dims[1]==W,"Unknown spectral atlas");
        memcpy(&light,p+16,sizeof(light));memcpy(&view,p+16+sizeof(light),sizeof(view));
        spectra.resize(count);memcpy(spectra.data(),p+16+4*sizeof(Wave),count*sizeof(Wave));
        for(const auto &row:spectra) for(float v:row) require(v>=0 && v<6,"Invalid spectral data");
        for(int i=0;i<W;i++) {
            require(light[i]>0 && light[i]<2,"Invalid illuminant");
            for(const auto &v:view) require(std::abs(v[i])<1,"Invalid observer data");
        }
    }
};
// Smooth analytic approximations to broad features on Kodak's published
// log-sensitivity and D-min plots. Heights here are relative LINEAR weights.
// E-4050 p.4, E-7022 p.4 and F-4017 p.8. No stock scans are embedded.
inline float asym(float w,float peak,float left,float right) {
    return bell(w,peak,w<peak?left:right);
}
inline V negativeSensitivity(float w,bool gold) {
    float b=gold?.55f*bell(w,439,35)+.62f*asym(w,470,10,7)+.30f*bell(w,406,15):
                 .76f*bell(w,429,33)+.40f*asym(w,469,12,9)+.47f*bell(w,402,12);
    b*=1/(1+std::exp((w-(gold?484:489))/5));
    float g=asym(w,gold?548:550,21,16)+.25f*bell(w,505,19)+.095f*bell(w,402,18);
    float r=gold?asym(w,654,21,12)+.25f*bell(w,613,22)+.028f*bell(w,403,13):
                 asym(w,654,14,10)+.60f*bell(w,622,21)+.09f*bell(w,586,14);
    return {r,g,b};
}
inline float minimumDensity(float w,bool gold) {
    float rise=1/(1+std::exp((w-(gold?584:579))/10));
    return (gold?.225f:.18f)+.43f*rise+(gold?.335f:.185f)*bell(w,442,27)
           +.10f*bell(w,702,36)+(gold?0.f:.12f*bell(w,505,12));
}
inline float trixSensitivity(float w) {
    // Broad blue/violet response, dip near 500 nm, red falls off near 650.
    float logRelative=-.26f+.26f*bell(w,386,61)-.27f*bell(w,500,25)
                     -.055f*bell(w,598,10);
    return std::pow(10.f,logRelative)/(1+std::exp((w-634.f)/5.f));
}
struct Emulsion {
    bool mono,slide,cine;
    Stock s; Paper paper;
    vector<V> response;
    M scan{},unmix{},paperUnmix{};
    array<V,W> dye{},reader{},printDye{},paperView{};
    Lut trans{},film{},print{};
    float pivot, strength, floor, speed;
    Emulsion(const Atlas &a,const Stock &st,Paper p,float push):
        mono(st.family=="bw"),slide(st.family=="slide"),cine(st.family=="cine"),s(st),paper(p) {
        bool gold=s.id=="G200",portra=s.id=="P400",trix=s.id=="X400";
        speed=s.granularity/100.f;
        strength=s.sat*(1+.032f*push);
        floor=std::min(.16f,s.black*.70f+p.base*.80f+std::max(0.f,push)*.0016f);
        // Film sensitivity times the scene illuminant. Approximate channel
        // peaks and bandwidths vary with the stock's warm/foliage controls.
        array<V,W> sense{};
        V white{},clear{};
        for(int j=0;j<W;j++) {
            float w=380+5*j;
            float width=(slide?-2.f:cine?3.f:0.f)+speed*4;
            float r=bell(w,610+70*s.warmRange+80*s.warm,34+width);
            float g=bell(w,543+55*s.greenRange+55*s.green,30+width);
            float b=bell(w,451-50*s.warm,25+width);
            V filmSense={r+.045f*g,g+.02f*b,b+.025f*g};
            if(gold||portra)filmSense=negativeSensitivity(w,gold);
            if(mono) {
                float pan=(.65f+5*s.green)*bell(w,540,49)+(.42f+5*s.warm)*bell(w,613+300*s.warm,37)
                          +(.38f-3*s.warm)*bell(w,444,33);
                filmSense=neutral(trix?trixSensitivity(w):pan);
            }
            // Partitioned dye absorbances make equal layer densities neutral
            // after base compensation, at every wavelength.
            V d={bell(w,653+65*s.warmRange,46+width)+.018f,
                 bell(w,544+50*s.greenRange,33+width)+.016f,
                 bell(w,433-45*s.warm,42+width)+.014f};
            float total=d[0]+d[1]+d[2];
            float mask=slide?.025f:(cine?.10f:.15f)+(.32f+2*s.warm)*b+.15f*g;
            if(gold||portra)mask=minimumDensity(w,gold);
            float lamp=a.light[j]*std::exp((w-550)*(.0024f+paper.tint*.04f));
            float bandwidth=(1.05f-p.contrast)*28;
            V paperSense={bell(w,638,30+bandwidth),bell(w,544,24+bandwidth),bell(w,448,26+bandwidth)};
            // Reflection print / positive stock, observed under D50. Model
            // both optical paths through a reflection print as one net density.
            V pd={bell(w,cine?657:644,44+bandwidth)+.012f,
                  bell(w,cine?545:549,31+bandwidth)+.015f,
                  bell(w,439,39+bandwidth)+.018f};
            float pdTotal=pd[0]+pd[1]+pd[2];
            for(int c=0;c<3;c++) {
                printDye[j][c]=pd[c]/pdTotal;paperView[j][c]=a.view[c][j];
                sense[j][c]=a.light[j]*filmSense[c];white[c]+=sense[j][c];
                dye[j][c]=d[c]/total;
                reader[j][c]=(slide?a.view[c][j]:lamp*paperSense[c])*std::pow(10.f,-mask);
                clear[c]+=reader[j][c];
            }
        }
        M coupling{},paperCoupling{};
        for(int j=0;j<W;j++) for(int c=0;c<3;c++) {
            sense[j][c]/=white[c];reader[j][c]/=clear[c];
            for(int k=0;k<3;k++) {
                coupling[c][k]+=reader[j][c]*dye[j][k];
                paperCoupling[c][k]+=paperView[j][c]*printDye[j][k];
            }
        }
        // Each film/paper combination gets its own clear-base balance and
        // linearized inverse of the dye-to-reader Jacobian on the neutral axis.
        unmix=inverse(coupling);
        paperUnmix=inverse(paperCoupling);
        response.resize(a.spectra.size());
        for(size_t i=0;i<response.size();i++) {
            V v{};
            for(int j=0;j<W;j++) for(int c=0;c<3;c++) v[c]+=a.spectra[i][j]*sense[j][c];
            response[i]=v;
        }
        if(!mono) {
            M primary{};
            for(int c=0;c<3;c++) for(int k=0;k<3;k++) primary[c][k]=response[k*N*N][c];
            for(auto &row:primary) {float sum=row[0]+row[1]+row[2];for(float &x:row)x/=sum;}
            scan=inverse(primary);
        }
        // Two softened knees in log exposure. Push changes toe, fog,
        // useful contrast and the shoulder separately, with a grey pivot.
        float toe=1.20f+(cine?.16f:0.f)-.085f*push-.12f*speed;
        float shoulder=(slide?1.04f:cine?1.60f:1.36f)-.060f*push;
        // The Gold plot bends visibly earlier than the long Portra straight
        // section. Keep the print grey anchor independent of this choice.
        if(gold)shoulder-=.19f;
        if(portra)shoulder+=.29f;
        float gamma=(mono?.76f:cine?.60f:slide?.85f:.68f);
        float slope=gamma*s.contrast*std::exp2(.128f*push);
        auto knee=[](float x){return std::log10(1+std::pow(10.f,x*1.52f))/1.52f;};
        auto hd=[&](float x){
            float h=std::log10(std::max(x,1e-8f)/.18f);
            return slope*(knee(h+toe)-knee(h-shoulder));
        };
        pivot=hd(.18f);
        float grad=(slide?1.62f:mono?1.48f:cine?1.29f:1.40f)*p.contrast/gamma;
        auto develop=[&](float d){return 1/(1+std::pow(10.f,.64f-grad*(d-pivot)));};
        float black=develop(0),whitePoint=develop(hd(1));
        auto norm=[&](float d){return (develop(d)-black)/(whitePoint-black);};
        float centre=norm(pivot);
        float target=(slide?.193f:mono?.215f:cine?.212f:.222f)-.006f*push;
        float offset=(target-centre)/(centre*(1-centre));
        for(int i=0;i<=4096;i++) {
            float v=i/4096.f;
            trans[i]=std::pow(10.f,-v*5.f);
            film[i]=hd(v*2.f);
            float y=norm(v*5.f);
            if(y>1) y=1+.033f*(1-std::exp(-(y-1)/.033f));
            else y+=offset*y*(1-y);
            print[i]=floor+(.966f-floor)*y;
        }
    }
    V expose(V rgb) const {
        int c=rgb[1]>rgb[0]?1:0;if(rgb[2]>rgb[c])c=2;
        float m=rgb[c];if(m<=0)return {};
        float u=rgb[(c+1)%3]*(N-1)/m,v=rgb[(c+2)%3]*(N-1)/m;
        int x=std::min(N-2,(int)u),y=std::min(N-2,(int)v);
        const V *base=response.data()+c*N*N+y*N+x;
        V a=mix(mix(base[0],base[1],u-x),mix(base[N],base[N+1],u-x),v-y);
        for(float &q:a)q*=m;
        if(mono)return a;
        // Partial colour correction keeps the stock's response to spectra
        // between primaries. Avoid throwing away very saturated exposures.
        V corrected=mix(a,prod(scan,a),.82f);
        V out=mix(rgb,corrected,.78f);
        float y0=luma(out);
        out=mix(neutral(y0),out,strength);
        float warm=s.warmRange*std::max(0.f,out[0]-std::max(out[1],out[2]));
        float green=s.greenRange*std::max(0.f,out[1]-std::max(out[0],out[2]));
        out[0]+=green;out[1]+=warm;out[2]-=.40f*(green+warm);
        return out;
    }
    V process(V rgb) const {
        V d=expose(rgb);
        for(float &v:d)v=sample(film,v*.5f);
        if(mono)return neutral(sample(print,d[0]*.2f));
        // Gentle interlayer inhibition in developed density, neutral invariant.
        d=mix(neutral(luma(d)),d,1.055f+.06f*(s.sat-1));
        if(slide)for(float &v:d)v=-std::log10(std::max(.00001f,sample(print,v*.2f)));
        V reading{};
        for(int j=0;j<W;j++) {
            float t=sample(trans,dot(d,dye[j])*.2f);
            for(int c=0;c<3;c++) reading[c]+=t*reader[j][c];
        }
        if(slide) {
            // Direct D50 transmission to linear P3 through the CIE observer.
            reading=mix(reading,prod(unmix,reading),.70f);
        } else {
            // Paper sees light through the negative. The three log exposures
            // are referenced to the clear base before print development.
            for(float &v:reading)v=-std::log10(std::max(1e-6f,v));
            reading=mix(reading,prod(unmix,reading),.83f);
            for(int c=0;c<3;c++)d[c]=-std::log10(std::max(1e-5f,sample(print,reading[c]*.2f)));
            reading={};
            for(int j=0;j<W;j++) {
                float r=sample(trans,dot(d,printDye[j])*.2f);
                for(int c=0;c<3;c++)reading[c]+=r*paperView[j][c];
            }
            reading=mix(reading,prod(paperUnmix,reading),.74f);
        }
        // The observer has signed P3 weights. Limit large excursions from
        // layer transmittance or reflectance at the display's gamut boundary.
        for(int c=0;c<3;c++) {
            float ref=sample(trans,d[c]*.2f);
            float margin=.62f*ref*(1-ref)+.002f;
            float delta=reading[c]-ref;
            reading[c]=ref+margin*delta/std::sqrt(margin*margin+delta*delta);
        }
        float y=std::clamp(luma(reading),0.f,1.f);
        float balance=3.5f*y*(1-y);
        reading[0]+=s.warm*balance*.49f;reading[1]+=s.green*balance*.60f;
        reading[2]-=s.warm*balance*.62f;
        return compress(reading);
    }
};
// Estimate a separate grain envelope for each emulsion layer. The two
// populations represent different activation thresholds. Noise in density
// passes through the derivative of transmission into linear display light.
struct GrainProfile {
    array<Lut,3> sigma;
    float independent;
    GrainProfile(Stock s,Paper p,float push) {
        bool mono=s.family=="bw";
        float coarse=s.granularity*.01f;
        independent=mono?0.f:.12f+.11f*coarse;
        for(int c=0;c<3;c++) {
            float offset=mono?0.f:(c-1)*(.055f+s.warm*.7f);
            float threshold=.46f+offset+.04f*push;
            for(int i=0;i<=4096;i++) {
                float value=i/4096.f;
                float density=-std::log10(std::max(.001f,value));
                float fine=bell(density,threshold,.30f+.06f*coarse);
                float large=bell(density,.97f+offset,.47f);
                float scatter=(1-coarse*.36f)*fine+(.34f+coarse*.45f)*large;
                float amplitude=(.0025f+.147f*std::sqrt(value)*(1-value)*(.36f+.72f*scatter));
                sigma[c][i]=amplitude*p.contrast;
            }
        }
    }
};
// A temporary cube amortizes the wavelength integrations over a whole render.
// Square-root spacing protects darks. Tetrahedral interpolation keeps grey
// samples on the calibrated grey axis (including exact cell diagonals).
struct Cube {
    static constexpr int L=49;
    vector<V> table;
    explicit Cube(const Emulsion &model):table(L*L*L) {
        auto *dst=table.data();const auto *m=&model;
        dispatch_apply(L,dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^(size_t z){
            auto axis=[](int i){float x=i*(1.2f/(L-1));return x*x;};
            for(int y=0;y<L;y++) for(int x=0;x<L;x++)
                dst[(z*L+y)*L+x]=m->process({axis(x),axis(y),axis((int)z)});
        });
    }
    V lookup(V rgb) const {
        int stride[3]={1,L,L*L},index=0;V frac;
        for(int c=0;c<3;c++){
            float u=std::sqrt(std::clamp(rgb[c],0.f,1.44f))*((L-1)/1.2f);
            int i=std::min(L-2,(int)u);index+=i*stride[c];frac[c]=u-i;
        }
        auto order=[&](int a,int b){if(frac[a]<frac[b]){
            std::swap(frac[a],frac[b]);std::swap(stride[a],stride[b]);}};
        order(0,1);order(1,2);order(0,1);
        const V *p=&table[index];V a=p[0],b=p[stride[0]],c=p[stride[0]+stride[1]],d=p[L*L+L+1];
        for(int k=0;k<3;k++) a[k]+=frac[0]*(b[k]-a[k])+frac[1]*(c[k]-b[k])+frac[2]*(d[k]-c[k]);
        return a;
    }
};
}
