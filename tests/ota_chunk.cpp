#include "../firmware/DeskPad/OTAChunk.h"
#include <cassert>
#include <cstring>
#include <string>
#include <array>
int main() {
    using namespace OTAChunk;
    std::array<uint8_t,binaryLimit+1> output{};
    output.back()=0x9b;
    size_t n=0;
    auto valid=[&](const char* encoded,bool b64,const char* expected){
        assert(decode(encoded,b64,output.data(),binaryLimit,n));
        assert(n==strlen(expected));
        assert(!memcmp(output.data(),expected,n));
    };
    valid("666f6f",false,"foo");
    valid("Zg==",true,"f");
    valid("Zm8=",true,"fo");
    valid("Zm9v",true,"foo");
    valid("Zm9vYmFy",true,"foobar");
    auto malformed=[&](const char* s,bool b64) {
        n=100;assert(!decode(s,b64,output.data(),binaryLimit,n));assert(n==0);
    };
    malformed("",true);malformed("Zg=",true);malformed("Z===",true);
    malformed("Zg=A",true);malformed("Zg==Zm9v",true);
    malformed("Zh==",true);malformed("Zm9=",true); // noncanonical padding bits
    malformed("Zg!=",true);malformed("Zm v",true);
    malformed("a",false);malformed("xz",false);
    std::string hex(textLimit,'f');
    assert(decode(hex.c_str(),false,output.data(),binaryLimit,n)&&n==hexLimit);
    for(size_t i=0;i<n;++i)assert(output[i]==255);
    std::string b64(textLimit,'/');
    assert(decode(b64.c_str(),true,output.data(),binaryLimit,n)&&n==binaryLimit);
    for(size_t i=0;i<n;++i)assert(output[i]==255);
    assert(output.back()==0x9b);
    assert(!decode(b64.c_str(),true,output.data(),binaryLimit-1,n)&&n==0);
    b64+="AAAA";malformed(b64.c_str(),true);
    assert(output.back()==0x9b);
}
