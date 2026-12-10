#pragma once
namespace fp {
// Band-limited texture in the source. A deadband rejects fine sensor noise;
// strong edges are suppressed to keep the result local to weak shadow detail.
struct ShadowTexture {
    std::vector<int16_t> adjustments;
    ShadowTexture(const Pixel *data,size_t w,size_t h,float scale,ShadowSettings settings) {
        auto small=std::max(1,(int)std::lround(2*scale));
        auto large=std::max(small+1,(int)std::lround(9*scale));
        if(std::min(w,h)<size_t(2*large+1))return;
        const size_t n=w*h;
        std::vector<uint8_t> guide(n), fine(n), surround(n);
        static const auto encodeGuide=[](){
            std::array<uint8_t,4097> t{};
            for(size_t i=0;i<t.size();i++)t[i]=(uint8_t)std::lround(255*std::min(1.f,Correction::enc(i/4096.f)*2.5f));
            return t;
        }();
        for(size_t i=0;i<n;i++)
            guide[i]=encodeGuide[(int)std::lround(std::clamp(luminance(data[i]),0.f,1.f)*4096)];
        vImage_Buffer input={(void*)guide.data(),h,w,w};
        auto smooth=[&](std::vector<uint8_t> &v,int radius){
            vImage_Buffer dst={v.data(),h,w,w};
            auto k=(uint32_t)(2*radius+1);
            require(vImageBoxConvolve_Planar8(&input,&dst,nullptr,0,0,k,k,0,kvImageEdgeExtend)==kvImageNoError,"Shadow texture filter failed");
        };
        smooth(fine,small);smooth(surround,large);
        // Estimate high-frequency energy over a neighborhood, independently
        // of the individual pixel that is about to be rendered.
        for(size_t i=0;i<n;i++)guide[i]=std::abs(int(guide[i])-int(fine[i]));
        std::vector<uint8_t> noise(n);
        smooth(noise,large);
        for(size_t i=0;i<n;i++)guide[i]=std::abs(int(fine[i])-int(surround[i]));
        std::vector<uint8_t> activity(n);
        smooth(activity,large);
        adjustments.resize(n);
        const float end=settings.join*255;
        for(size_t i=0;i<n;i++) {
            float tone=fine[i]/2.5f;
            float d=(static_cast<int>(fine[i])-surround[i])/2.5f;
            float mag=std::abs(d);
            float fade=std::clamp((end-tone)/20.f,0.f,1.f);
            float edge=std::clamp((18.f-mag)/10.f,0.f,1.f);
            float floor=.7f+1.35f*noise[i]/2.5f;
            float change=std::min(3.5f,settings.strength*.92f*std::max(0.f,mag-floor))*edge*fade*fade*(3-2*fade);
            // Return to the unmodified midtones gradually. A small rising
            // slope through dark grey compensates for the toe's transition.
            float grey=std::clamp((tone-22.f)/40.f,0.f,1.f);
            float tail=std::clamp((98.f-tone)/36.f,0.f,1.f);
            float structured=std::clamp((activity[i]-.35f*noise[i]-.8f)/4.f,0.f,1.f);
            float delta=4.8f*settings.strength/.6f*grey*tail*tail*(3-2*tail)*structured*structured*(3-2*structured);
            float source=std::clamp((Correction::dec(100.f/255)-luminance(data[i]))/
                                    (Correction::dec(100.f/255)-Correction::dec(78.f/255)),0.f,1.f);
            float total=std::clamp((std::copysign(change,d)+delta)*source,-3.9f,6.5f);
            adjustments[i]=(int16_t)std::lround(total*32);
        }
    }
    V apply(V color,size_t index) const {
        if(adjustments.empty() || !adjustments[index])return color;
        float y=.22897456f*color[0]+.69173852f*color[1]+.07928691f*color[2];
        float change=adjustments[index]/(32.f*255.f);
        // Soft limit at the darkest print values to avoid clipping texture.
        float base=Correction::enc(y);
        if(change<0)change=std::max(change,-.33f*base);
        float delta=Correction::dec(base+change)-y;
        for(float &c:color)c=std::clamp(c+delta*(c+1e-5f)/(y+1e-5f),0.f,1.f);
        return color;
    }
};
}

