// Calibrated in encoded display luminance. Applied to the common color cube,
// before the spatial film model, for identical preview and print behavior.
#pragma once
namespace fp {
struct ShadowSettings {float join,strength;};
static ShadowSettings separateShadows(Cube &cube, NSString *directory, NSString *stock) {
    NSString *table=[NSString stringWithContentsOfFile:[directory stringByAppendingPathComponent:@"Shadows.tsv"]
                                               encoding:NSUTF8StringEncoding error:nil];
    float join=0, strength=0;
    for (NSString *line in [table componentsSeparatedByString:@"\n"]) {
        NSArray<NSString *> *row=[line componentsSeparatedByString:@"\t"];
        if(row.count!=3 || ![row[0] isEqualToString:stock]) continue;
        join=number(row[1],58,90)/255.f;
        strength=number(row[2],.26,.66);
        break;
    }
    require(join>0 && strength>0,"Missing shadow calibration for this stock");
    constexpr int n=Cube::L;
    auto Y=[](V p){return .22897456f*p[0]+.69173852f*p[1]+.07928691f*p[2];};
    auto neutral=[&](float x){
        float v=Correction::dec(x);
        return Correction::enc(Y(cube.lookup({v,v,v})));
    };
    // Sample the current paper/stop before touching the cube. Retain its
    // black point and shoulder; a chromatic shadow gets the same luminance
    // offset as a grey of equal input luminance.
    const float black=neutral(0), span=std::max(0.f,neutral(join)-black);
    std::array<float,257> lift{};
    for(int i=1;i<256;i++) {
        float t=i/256.f, x=t*join;
        float missing=std::max(0.f,black+t*span-neutral(x));
        float f=std::clamp((1-t)/.5f,0.f,1.f);
        float cap=7.5f/255.f;
        lift[i]=.16f*cap*std::tanh(strength*missing/cap)*f*f*(3-2*f);
    }
    const float limit=Correction::dec(join);
    for(int b=0;b<n;b++) for(int g=0;g<n;g++) for(int r=0;r<n;r++){
        float linear=Y({r*r/1600.f,g*g/1600.f,b*b/1600.f});
        if(linear<=0 || linear>=limit)continue;
        float u=256*Correction::enc(linear)/join;
        int i=std::clamp(int(u),0,255);
        float offset=lift[i]+(u-i)*(lift[i+1]-lift[i]);
        if(offset<=0)continue;
        V &p=cube.table[(b*n+g)*n+r];
        float y=Y(p), change=Correction::dec(Correction::enc(y)+offset)-y;
        for(float &c:p)c=std::clamp(c+change*(c+1e-5f)/(y+1e-5f),0.f,1.f);
    }
    return {join,strength};
}
}

