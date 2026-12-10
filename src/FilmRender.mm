// AnfangChrome spectral and classic renderers. Only Apple system frameworks are used.
#import <Foundation/Foundation.h>
#import <CoreImage/CoreImage.h>
#import <ImageIO/ImageIO.h>
#import <Accelerate/Accelerate.h>
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <fcntl.h>
#include <sys/stat.h>
#include <memory>
#include <stdexcept>
#include <string>
#include <vector>
#include <unistd.h>

using std::array;
using std::string;
using std::vector;
using Pixel = array<float,4>;
using Lut = array<float,4097>;

static void require(bool ok, const char *message) {
    if (!ok) throw std::runtime_error(message);
}
static NSURL *url(NSString *path) { return [NSURL fileURLWithPath:path]; }
static double number(NSString *s, double low, double high) {
    const char *start = s.UTF8String;
    char *end = nullptr;
    double x = strtod(start, &end);
    require(end && end != start && !*end && std::isfinite(x) && x >= low && x <= high, "Invalid numeric parameter");
    return x;
}
static CIContext *context() {
    static CIContext *ctx = [CIContext contextWithOptions:@{kCIContextCacheIntermediates:@NO, kCIContextUseSoftwareRenderer:@YES}];
    return ctx;
}
static CIImage *readImage(NSURL *file) {
    CIImage *image = [CIImage imageWithContentsOfURL:file options:@{kCIImageApplyOrientationProperty:@YES}];
    require(image && !CGRectIsEmpty(image.extent) && !CGRectIsInfinite(image.extent), "Cannot decode input image");
    return [image imageByApplyingTransform:CGAffineTransformMakeTranslation(-image.extent.origin.x,-image.extent.origin.y)];
}
static NSDictionary *properties(NSURL *file) {
    CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)file,nullptr);
    require(source, "Cannot read image metadata");
    NSDictionary *p = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source,0,nullptr));
    CFRelease(source);
    return p ?: @{};
}
enum class Output { PreviewJPEG, FinalJPEG, TIFF };
static void writeImage(CIImage *image, NSString *path, Output output, NSDictionary *source, NSString *recipe, NSDictionary *geometry=nil) {
    const bool jpeg=output!=Output::TIFF;
    // Keep the temporary crop in Lightroom's wide source space. Clipping to
    // Display P3 here would change some saturated colours before development.
    CGColorSpaceRef color = CGColorSpaceCreateWithName(jpeg ? kCGColorSpaceSRGB :
        (geometry ? kCGColorSpaceROMMRGB : kCGColorSpaceDisplayP3));
    CGImageRef raster = [context() createCGImage:image fromRect:image.extent format:jpeg?kCIFormatRGBA8:kCIFormatRGBA16 colorSpace:color];
    CGColorSpaceRelease(color);
    require(raster, "Cannot convert image to output color space");
    // Stage next to destination. Atomic no-replace publication also works across concurrent exports.
    NSString *tmp = [[path stringByDeletingLastPathComponent] stringByAppendingPathComponent:
                      [@".anfangchrome-" stringByAppendingString:NSUUID.UUID.UUIDString]];
    CGImageDestinationRef dest=CGImageDestinationCreateWithURL((__bridge CFURLRef)url(tmp),jpeg?CFSTR("public.jpeg"):CFSTR("public.tiff"),1,nullptr);
    if (!dest) { CGImageRelease(raster); throw std::runtime_error("Cannot create output file"); }
    NSMutableDictionary *tags=[NSMutableDictionary dictionary];
    for (NSString *key in @[(id)kCGImagePropertyIPTCDictionary,(id)kCGImagePropertyGPSDictionary])
        if (source[key]) tags[key]=source[key];
    NSMutableDictionary *exif=[source[(id)kCGImagePropertyExifDictionary] mutableCopy] ?: [NSMutableDictionary dictionary];
    [exif removeObjectForKey:(id)kCGImagePropertyExifPixelXDimension];
    [exif removeObjectForKey:(id)kCGImagePropertyExifPixelYDimension];
    [exif removeObjectForKey:(id)kCGImagePropertyExifColorSpace];
    if (recipe) {
        NSString *existing=exif[(id)kCGImagePropertyExifUserComment];
        exif[(id)kCGImagePropertyExifUserComment]= [existing isKindOfClass:NSString.class] && existing.length ? [NSString stringWithFormat:@"%@\n%@",existing,recipe] : recipe;
    }
    tags[(id)kCGImagePropertyExifDictionary]=exif;
    NSMutableDictionary *tiff=[NSMutableDictionary dictionary];
    NSDictionary *old=source[(id)kCGImagePropertyTIFFDictionary];
    for (NSString *key in @[(id)kCGImagePropertyTIFFArtist,(id)kCGImagePropertyTIFFCopyright,(id)kCGImagePropertyTIFFImageDescription,(id)kCGImagePropertyTIFFMake,(id)kCGImagePropertyTIFFModel])
        if (old[key]) tiff[key]=old[key];
    if (geometry) {
        NSData *json=[NSJSONSerialization dataWithJSONObject:geometry options:0 error:nil];
        tiff[(id)kCGImagePropertyTIFFImageDescription]=[[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding];
    }
    if (!jpeg) tiff[(id)kCGImagePropertyTIFFCompression]=@5;
    tags[(id)kCGImagePropertyTIFFDictionary]=tiff;
    tags[(id)kCGImagePropertyOrientation]=@1;
    // On ImageIO, maximum quality preserves the full chroma grid. Values
    // through 0.99 can still use 4:2:0. Check the encoded SOF in regression tests.
    if (jpeg) tags[(id)kCGImageDestinationLossyCompressionQuality]=
        output==Output::PreviewJPEG ? @1.0 : @0.95;
    CGImageDestinationAddImage(dest,raster,(__bridge CFDictionaryRef)tags);
    bool ok=CGImageDestinationFinalize(dest);
    CFRelease(dest); CGImageRelease(raster);
    // Use a no-clobber publication primitive; fail safely on filesystems without it.
    if (ok && renamex_np(tmp.fileSystemRepresentation,path.fileSystemRepresentation,RENAME_EXCL)==0) return;
    // Some SMB servers support exclusive creation and ordinary rename, but not RENAME_EXCL.
    if (ok && (errno==ENOTSUP || errno==EINVAL || errno==ENOSYS)) {
        int reservation=open(path.fileSystemRepresentation,O_CREAT|O_EXCL|O_WRONLY,0600);
        if (reservation>=0) {
            struct stat owned{},current{};
            bool ours=fstat(reservation,&owned)==0 && lstat(path.fileSystemRepresentation,&current)==0
                      && current.st_dev==owned.st_dev && current.st_ino==owned.st_ino;
            if (ours && rename(tmp.fileSystemRepresentation,path.fileSystemRepresentation)==0) {
                close(reservation);return;
            }
            int failure=errno;
            if (ours) unlink(path.fileSystemRepresentation);
            close(reservation);errno=failure;
        }
    }
    int saved=errno;
    unlink(tmp.fileSystemRepresentation);
    throw std::runtime_error(ok ? string("Cannot publish output: ")+strerror(saved) : "Image encoding failed");
}

struct Stock { string family; float contrast, sat, warm, green, black, warmRange, greenRange, granularity; string id; float halation; string stockMedium; };
static Stock loadStock(NSString *file, NSString *key) {
    NSString *content=[NSString stringWithContentsOfFile:file encoding:NSUTF8StringEncoding error:nil];
    require(content!=nil,"Cannot read stock catalog");
    for (NSString *line in [content componentsSeparatedByString:@"\n"]) {
        NSArray<NSString *> *v=[line componentsSeparatedByString:@"\t"];
        if (v.count==13 && [v[0] isEqualToString:key]) {
            return {v[2].UTF8String, (float)number(v[3],0.4,2), (float)number(v[4],0,2),
                    (float)number(v[5],-0.15,0.15), (float)number(v[6],-0.15,0.15), (float)number(v[7],0,0.1),
                    (float)number(v[11],-25,25)/100, (float)number(v[12],-25,25)/100,(float)number(v[8],0,100),key.UTF8String,(float)number(v[9],0,100),v[10].UTF8String};
        }
    }
    throw std::runtime_error("Unknown film");
}
struct Paper { float contrast, base, tint; };
static Paper paperFor(const string &id,const string &family) {
    if (family=="negative" && id=="gloss") return {1.05f,0.002f,0};
    if (family=="negative" && id=="matte") return {0.93f,0.015f,0.009f};
    if (family=="bw" && id=="silver") return {1.03f,0.002f,0};
    if (family=="bw" && id=="fiber") return {1.10f,0.004f,0.065f};
    if (family=="slide" && id=="lightbox") return {1.0f,0.001f,0};
    if (family=="slide" && id=="projector") return {1.11f,0.004f,0.032f};
    if (family=="cine" && id=="cinema") return {1.13f,0.006f,0.013f};
    if (family=="cine" && id=="neutral") return {0.96f,0.009f,0};
    throw std::runtime_error("Incompatible output medium");
}
static Lut toneCurve(const Stock &s,Paper paper,float push) {
    // Smooth toe and shoulder in density space, anchored near middle gray.
    const bool slide=s.family=="slide";
    const float slope=s.contrast*std::exp2(0.15f*push);
    auto response=[&](float exposure) {
        float x=std::log10(std::max(exposure,1e-7f)/0.18f);
        if (slide) return 1.f/(1.f+std::pow(10.f,0.61f - x*slope*paper.contrast*1.28f));
        float negativeDensity=0.16f+slope*std::log10(1.f+std::pow(10.f,x+0.72f));
        float paperLogExposure=0.16f+0.79f*slope-negativeDensity;
        return 1.f/(1.f+std::pow(10.f,0.60f+paperLogExposure*1.68f*paper.contrast));
    };
    float low=response(0), high=response(1);
    Lut table;
    for (size_t i=0;i<table.size();i++) {
        float v=(response(i/4096.f)-low)/(high-low);
        table[i]=s.black+paper.base+(1-s.black-paper.base)*v;
    }
    return table;
}
static float sample(const Lut &table,float x) {
    float q=std::clamp(x,0.f,1.f)*4096;
    unsigned i=std::min((unsigned)q,4095u);
    return table[i]+(q-i)*(table[i+1]-table[i]);
}
#include "Spectral.hpp"
#include "Calibration.hpp"
#include "Process.hpp"
#include "Detail.hpp"
#include "Shadows.hpp"
static uint32_t mixHash(uint32_t v) {
    v^=v>>16; v*=0x7feb352du; v^=v>>15; v*=0x846ca68bu; return v^(v>>16);
}
static float noise(uint32_t seed,int x,int y) {
    return (mixHash(seed ^ ((uint32_t)x*0x9e3779b1u) ^ ((uint32_t)y*0x85ebca6bu))>>8)*(2.f/16777216.f)-1;
}
static unsigned haloRadius(size_t longSide) { return std::clamp((unsigned)std::lround(longSide*0.0025),1u,48u); }
static float luminance(const Pixel &p) {return 0.229f*p[0]+0.692f*p[1]+0.079f*p[2];}

struct Geometry { int w,h,originX=0,originY=0,cutX=0,cutY=0,cutW,cutH; float scale=1; };
#include "ShadowTexture.hpp"
#include "Spatial.hpp"
static NSDictionary *describe(const Geometry &g) {
    return @{@"filmProofGeometry":@1,@"w":@(g.w),@"h":@(g.h),@"x":@(g.originX),@"y":@(g.originY),
             @"cx":@(g.cutX),@"cy":@(g.cutY),@"cw":@(g.cutW),@"ch":@(g.cutH),@"scale":@(g.scale)};
}
static Geometry geometryFor(NSDictionary *tags,int w,int h,bool proof) {
    Geometry g={w,h,0,0,0,0,w,h,1};
    if (!proof) return g;
    NSString *desc=tags[(id)kCGImagePropertyTIFFDictionary][(id)kCGImagePropertyTIFFImageDescription];
    NSDictionary *p=desc ? [NSJSONSerialization JSONObjectWithData:[desc dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil] : nil;
    require([p isKindOfClass:NSDictionary.class] && [p[@"filmProofGeometry"] intValue]==1,"Invalid preview cache");
    g={[p[@"w"] intValue],[p[@"h"] intValue],[p[@"x"] intValue],[p[@"y"] intValue],[p[@"cx"] intValue],[p[@"cy"] intValue],[p[@"cw"] intValue],[p[@"ch"] intValue],[p[@"scale"] floatValue]};
    require(g.w>0 && g.h>0 && g.scale>0 && g.scale<=1 && g.cutX>=0 && g.cutY>=0 && g.cutW>0 && g.cutH>0 && g.cutX+g.cutW<=w && g.cutY+g.cutH<=h,"Invalid preview geometry");
    return g;
}
static CGRect crop(const Geometry &g) {return CGRectMake(g.cutX,g.cutY,g.cutW,g.cutH);}
static void prepare(NSArray<NSString *> *a) {
    require(a.count==8 || a.count==10,"prepare: master cache before fit|detail x y [width height]");
    CIImage *img=readImage(url(a[2]));
    int w=CGRectGetWidth(img.extent),h=CGRectGetHeight(img.extent);
    Geometry g={w,h,0,0,0,0,w,h,1};
    const int viewW=a.count==10?(int)number(a[8],64,8192):352,viewH=a.count==10?(int)number(a[9],64,8192):300;
    float x=number(a[6],0,1),y=number(a[7],0,1);
    if ([a[5] isEqualToString:@"fit"]) {
        g.scale=std::min({1.f,viewW/(float)w,viewH/(float)h});
        g.cutW=std::max(1,(int)std::lround(w*g.scale)); g.cutH=std::max(1,(int)std::lround(h*g.scale));
        if(g.scale<1) img=[img imageByApplyingFilter:@"CILanczosScaleTransform" withInputParameters:@{kCIInputScaleKey:@(g.scale),kCIInputAspectRatioKey:@1}];
        img=[img imageByCroppingToRect:crop(g)];
    } else {
        require([a[5] isEqualToString:@"detail"],"Unknown zoom");
        g.cutW=std::min(viewW,w);g.cutH=std::min(viewH,h);
        int cx=std::lround(x*(w-g.cutW)), cy=std::lround((1-y)*(h-g.cutH));
        int pad=std::max(18,fp::radiusFor(54,std::max(w,h),1))+4;
        g.originX=std::max(0,cx-pad); g.originY=std::max(0,cy-pad);
        g.cutX=cx-g.originX; g.cutY=cy-g.originY;
        CGRect area=CGRectMake(g.originX,g.originY,std::min(w,cx+g.cutW+pad)-g.originX,std::min(h,cy+g.cutH+pad)-g.originY);
        img=[[img imageByCroppingToRect:area] imageByApplyingTransform:CGAffineTransformMakeTranslation(-area.origin.x,-area.origin.y)];
    }
    writeImage(img,a[3],Output::TIFF,@{},nil,describe(g));
    writeImage([img imageByCroppingToRect:crop(g)],a[4],Output::PreviewJPEG,@{},nil);
}
static void render(NSArray<NSString *> *a) {
    require(a.count==13 || a.count==14,"render: input output catalog stock medium push grain halo seed proof|full jpeg|tiff [spectral|classic|matched]");
    NSString *engine=a.count==14?a[13]:@"spectral";
    bool matched=[engine isEqualToString:@"matched"];
    bool spectral=matched || [engine isEqualToString:@"spectral"];
    require(spectral || [engine isEqualToString:@"classic"],"Unknown film engine");
    NSString *paperName=a[6];
    Stock s=loadStock(a[4],a[5]);
    string requested=paperName.UTF8String;
    bool named=matched && requested.rfind("fp_",0)==0;
    Paper paper=paperFor(named?s.stockMedium:requested,s.family);
    fp::Process process;
    fp::ShadowSettings shadowSettings{};
    float push=number(a[7],-3,3),grain=number(a[8],0,100)/100,halo=number(a[9],0,100)/100;
    uint32_t seed=(uint32_t)number(a[10],0,2147483647);
    bool proof=[a[11] isEqualToString:@"proof"], jpeg=[a[12] isEqualToString:@"jpeg"];
    require((proof || [a[11] isEqualToString:@"full"]) && (jpeg || [a[12] isEqualToString:@"tiff"]),"Unknown render mode");
    std::unique_ptr<fp::Cube> model;
    std::unique_ptr<fp::Detail> detail;
    if(spectral) {
        fp::Atlas atlas([a[4] stringByDeletingLastPathComponent]);
        fp::Emulsion emulsion(atlas,s,paper,matched?0.f:push);
        model=std::make_unique<fp::Cube>(emulsion);
        if(matched) {
            fp::Correction fit([a[4] stringByDeletingLastPathComponent],a[5]);
            require(push==std::round(push),"Expected integral process stop");
            process.apply(fit,[a[4] stringByDeletingLastPathComponent],a[5],requested,requested==s.stockMedium,(int)push);
            fit.apply(*model,1.f,paper.tint);
            detail=std::make_unique<fp::Detail>([a[4] stringByDeletingLastPathComponent],a[5],process.spatial);
            detail->apply(*model,process.spatial!=nil || (push==0 && requested==s.stockMedium));
            shadowSettings=fp::separateShadows(*model,[a[4] stringByDeletingLastPathComponent],a[5]);
        }
    }
    const fp::Cube *cube=model.get();
    std::unique_ptr<fp::GrainProfile> envelope;
    if(spectral && !matched && grain>0)envelope=std::make_unique<fp::GrainProfile>(s,paper,push);
    const fp::GrainProfile *profile=envelope.get();
    NSURL *input=url(a[2]); CIImage *image=readImage(input);
    NSDictionary *meta=properties(input);
    size_t w=CGRectGetWidth(image.extent),h=CGRectGetHeight(image.extent);
    require(w>0 && h>0 && w<=200000 && h<=200000 && w*h<=250000000,"Image exceeds renderer dimensions");
    Geometry g=geometryFor(meta,(int)w,(int)h,proof);
    size_t n=w*h;
    // RGBAf rows stored by Core Image are in bitmap order (top first).
    NSMutableData *pixels=[NSMutableData dataWithLength:n*sizeof(Pixel)];
    auto data=(Pixel *)pixels.mutableBytes;
    CGColorSpaceRef space=CGColorSpaceCreateWithName(kCGColorSpaceExtendedLinearDisplayP3);
    [context() render:image toBitmap:data rowBytes:w*sizeof(Pixel) bounds:image.extent format:kCIFormatRGBAf colorSpace:space];
    std::unique_ptr<fp::ShadowTexture> texture;
    if(matched)texture=std::make_unique<fp::ShadowTexture>(data,w,h,g.scale,shadowSettings);
    const fp::ShadowTexture *shadow=texture.get();
    if(matched && (grain>0 || halo>0)) {
        try {
            fp::Spatial spatial([a[4] stringByDeletingLastPathComponent],a[5],grain,halo,process.grainStop,s,g,data,w,h,process.spatial,*detail);
            spatial.run(cube,data,w,h,g,seed,*shadow);
        } catch(...) { CGColorSpaceRelease(space); throw; }
    } else {
    vector<uint8_t> donors,blurred,inner;
    if(halo>0) {
        donors.resize(n); blurred.resize(n);
        for(size_t i=0;i<n;i++) donors[i]=(uint8_t)std::lround(255*std::clamp((luminance(data[i])-0.48f)*2.4f,0.f,1.f));
        unsigned r=std::max(1u,(unsigned)std::lround(haloRadius(std::max(g.w,g.h))*g.scale));
        unsigned kernel=2*r+1;
        vImage_Buffer src={donors.data(),h,w,w}, dst={blurred.data(),h,w,w};
        vImage_Error e=vImageTentConvolve_Planar8(&src,&dst,nullptr,0,0,kernel,kernel,0,kvImageEdgeExtend);
        if(spectral && e==kvImageNoError) {
            inner.resize(n);
            vImage_Buffer nearField={inner.data(),h,w,w};
            unsigned small=2*std::max(1u,r/3)+1;
            e=vImageTentConvolve_Planar8(&src,&nearField,nullptr,0,0,small,small,0,kvImageEdgeExtend);
        }
        if(e!=kvImageNoError){CGColorSpaceRelease(space);throw std::runtime_error("Halation convolution failed");}
    }
    Lut lut=toneCurve(s,paper,push);
    bool mono=s.family=="bw";
    float sat=s.sat*(1+0.04f*push);
    float strength=grain*(1+0.12f*push)*std::sqrt(g.scale);
    const uint8_t *light=donors.data(), *spread=blurred.data(), *nearField=inner.data();
    dispatch_apply(h,dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^(size_t yy){
        for (size_t xx=0; xx<w; ++xx) {
            size_t i=yy*w+xx; Pixel &v=data[i];
            float glow=halo>0 ? std::max(0, (int)spread[i]-(int)light[i])*(halo*0.24f/255.f):0;
            if(spectral) {
                float nearGlow=halo>0?std::max(0,(int)nearField[i]-(int)light[i])*(halo*.24f/255.f):0;
                fp::V color=cube->lookup({v[0]+glow+.38f*nearGlow,v[1]+.12f*glow+.26f*nearGlow,v[2]+.06f*nearGlow});
                if(shadow)color=shadow->apply(color,i);
                float tone=std::clamp(fp::luma(color),0.f,1.f);
                float tint=(matched?0.f:paper.tint)*(.25f+.75f*std::sqrt(tone));
                color[0]*=1+tint;color[2]*=1-tint;
                if(strength>0) {
                    int gx=g.originX+(int)(xx/g.scale);
                    int gy=g.h-1-g.originY-(int)((h-1-yy)/g.scale);
                    // Bilinear, spatially correlated agglomerates and smaller
                    // independent dye clouds, indexed in full-image coordinates.
                    float size=1.40f+s.granularity*.023f;
                    float u=gx/size,w0=gy/size;
                    int ix=(int)u,iy=(int)w0; u-=ix;w0-=iy;
                    uint32_t key=seed^0x9876abcd;
                    float clump=(1-w0)*((1-u)*noise(key,ix,iy)+u*noise(key,ix+1,iy))
                              +w0*((1-u)*noise(key,ix,iy+1)+u*noise(key,ix+1,iy+1));
                    float blend=.25f+.0024f*s.granularity;
                    float correlated=(1-blend)*noise(seed,gx,gy)+1.38f*blend*clump;
                    for(int k=0;k<3;k++){
                        float amplitude=strength*sample(profile->sigma[k],mono?tone:color[k]);
                        float cloud=mono?0.f:profile->independent*noise(seed^(0x9368e53du*(k+1)),gx,gy);
                        color[k]+=amplitude*(correlated+cloud);
                    }
                }
                for(int k=0;k<3;k++)v[k]=std::clamp(color[k],0.f,1.f);
                v[3]=1;continue;
            }
            float red=v[0]+glow, green=v[1]+glow*0.31f, blue=v[2]+glow*0.08f;
            // Independent warm/foliage cross-channel response. Neutral patches are invariant.
            float warmRange=s.warmRange*std::max(0.f,red-std::max(green,blue));
            float greenRange=s.greenRange*std::max(0.f,green-std::max(red,blue));
            red+=greenRange;
            green+=warmRange;
            blue-=0.4f*(warmRange+greenRange);
            float y=0.229f*red+0.692f*green+0.079f*blue;
            float tone=sample(lut,mono ? y+s.warm*(red-blue)+s.green*(green-blue):y);
            if(mono) {v[0]=tone;v[1]=tone;v[2]=tone;}
            else {
                v[0]=sample(lut,(y+(red-y)*sat)*(1+s.warm));
                v[1]=sample(lut,(y+(green-y)*sat)*(1+s.green));
                v[2]=sample(lut,(y+(blue-y)*sat)*(1-s.warm));
            }
            int gx=g.originX+(int)(xx/g.scale);
            int gy=g.h-1-g.originY-(int)((h-1-yy)/g.scale);
            float grainNoise=0;
            if(strength>0) {
                float fine=noise(seed,gx,gy);
                float clump=noise(seed^0x9876abcd,gx/2,gy/2);
                grainNoise=strength*(0.72f*fine+0.28f*clump)*(0.008f+0.105f*std::sqrt(std::max(0.f,tone*(1-tone))));
            }
            float tint=paper.tint*(0.25f+0.75f*std::sqrt(std::max(tone,0.f)));
            v[0]=std::clamp(v[0]*(1+tint)+grainNoise,0.f,1.f);
            v[1]=std::clamp(v[1]+grainNoise,0.f,1.f);
            v[2]=std::clamp(v[2]*(1-tint)+grainNoise,0.f,1.f);v[3]=1;
        }
    });
    }
    CIImage *out=[CIImage imageWithBitmapData:pixels bytesPerRow:w*sizeof(Pixel) size:CGSizeMake(w,h) format:kCIFormatRGBAf colorSpace:space];
    CGColorSpaceRelease(space);
    NSString *recipe=[NSString stringWithFormat:@"AnfangChrome/1.0.0 engine=%@ stock=%@ medium=%@ push=%@ grain=%@ halo=%@ seed=%@",engine,a[5],paperName,a[7],a[8],a[9],a[10]];
    const Output output=jpeg ? (proof ? Output::PreviewJPEG : Output::FinalJPEG) : Output::TIFF;
    writeImage([out imageByCroppingToRect:crop(g)],a[3],output,proof?@{}:meta,proof?nil:recipe);
}
int main(int argc,const char *argv[]) {
    @autoreleasepool {
        try {
            NSArray<NSString *> *args=NSProcessInfo.processInfo.arguments;
            require(argc>=2,"Specify prepare or render");
            if ([args[1] isEqualToString:@"prepare"]) prepare(args);
            else if ([args[1] isEqualToString:@"render"]) render(args);
            else throw std::runtime_error("Unknown command");
        } catch (const std::exception &e) {fprintf(stderr,"%s\n",e.what());return 1;}
    }
    return 0;
}
