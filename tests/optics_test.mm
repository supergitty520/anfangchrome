// No files other than the packaged numerical atlas and stock catalog are read.
#define main renderer_main
#include "../src/FilmRender.mm"
#undef main
#include <iostream>
using namespace fp;
int main(int argc,const char **argv) {@autoreleasepool {
    NSString *dir=@"AnfangChrome.lrplugin";
    Atlas a(dir);
    NSString *cat=[dir stringByAppendingPathComponent:@"Stocks.tsv"];
    NSString *tsv=[NSString stringWithContentsOfFile:cat encoding:NSUTF8StringEncoding error:nil];
    float minStep=10,maxGray=0,minMid=1,maxMid=0,maxErr=0,maxNeutralErr=0;
    int cases=0,fail=0;
    for(NSString *row in [tsv componentsSeparatedByString:@"\n"]) {
        NSArray *fields=[row componentsSeparatedByString:@"\t"];
        if(fields.count!=13||[fields[0] isEqualToString:@"id"])continue;
        Stock s=loadStock(cat,fields[0]);
        vector<string> names=s.family=="negative"?vector<string>{"gloss","matte"}:s.family=="slide"?vector<string>{"lightbox","projector"}:s.family=="bw"?vector<string>{"silver","fiber"}:vector<string>{"cinema","neutral"};
        for(auto &name:names) for(int step=-3;step<=3;step++) {
            Emulsion m(a,s,paperFor(name,s.family),step);
            float prev=-1;bool bad=false;
            for(int k=0;k<=512;k++){
                float x=k/512.f;
                V v=m.process(neutral(x*x));
                for(float t:v)if(!(t>=-1e-5f&&t<=1.00001f))bad=true;
                float y=luma(v);
                if(y<prev-.00001f)bad=true;
                if(k>0)minStep=std::min(minStep,y-prev);
                prev=y;
                if(s.family=="bw")maxGray=std::max(maxGray,fabsf(v[0]-v[2]));
            }
            float y=luma(m.process(neutral(.18f)));minMid=std::min(minMid,y);maxMid=std::max(maxMid,y);
            if(bad){if(fail<8)printf("nonmonotone %s %s %d\n",[fields[0] UTF8String],name.c_str(),step);fail++;}
            cases++;
        }
    }
    printf("pairs x push: %d; failures %d; smallest step %.8f; mono max channel mismatch %.8f; midgray linear %.4f .. %.4f\n",cases,fail,minStep,maxGray,minMid,maxMid);
    for(NSString *key in @[@"P400",@"G200",@"V050",@"D050",@"X400",@"HP5P",@"T500",@"E100",@"P160",@"P800",@"C800",@"DL32",@"E64T",@"D250"]){
        Stock s=loadStock(cat,key);
        Paper p=paperFor(s.family=="bw"?"silver":s.family=="slide"?"lightbox":s.family=="cine"?"cinema":"gloss",s.family);
        Emulsion m(a,s,p,0); Cube cube(m);
        vector<float> errors;
        for(int i=0;i<20000;i++){
            V u{};for(int k=0;k<3;k++){float t=(noise(632,i,k)+1)*.5f;u[k]=t*t;}
            V c=cube.lookup(u),ref=m.process(u);
            for(int k=0;k<3;k++)errors.push_back(fabsf(c[k]-ref[k]));
            V g=cube.lookup(neutral(u[0])),z=m.process(neutral(u[0]));
            maxNeutralErr=std::max(maxNeutralErr,fabsf(luma(g)-luma(z)));
        }
        std::sort(errors.begin(),errors.end());
        float q99=errors[(errors.size()*99)/100];maxErr=std::max(maxErr,q99);
        printf("%s 99%% %.5f worst %.5f: ",key.UTF8String,q99,errors.back());
        for(V in:vector<V>{{.18f,.18f,.18f},{.55f,.27f,.16f},{.11f,.24f,.07f},{.10f,.32f,.73f},{.75f,.06f,.05f}}){
            V out=cube.lookup(in);printf(" [%.3f %.3f %.3f]",out[0],out[1],out[2]);
        }printf("\n");
    }
    printf("max grey cube error %.6f\n",maxNeutralErr);
    return fail||cases!=672||maxGray>1e-5||minMid<.15||maxMid>.30||maxErr>.002||maxNeutralErr>.0015;
}}
