"""Run with python3 test/native_stem_export_test.py (requires clang++).

Checks voice recovery, sampler loop attacks, sampler WAV formats, master WAV and stem export using the complete
production engine offline; only Android logging and the audio-device API are stubbed.
No audio device or Android runtime is required.
Also checks Song Plan queue boundaries and sample-aligned track mutes.
"""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
cpp = root / "android/app/src/main/cpp"

oboe = r"""
#pragma once
#include <memory>
#include <cstdint>
namespace oboe {
enum class Result { OK, ErrorDisconnected };
enum class DataCallbackResult { Continue, Stop };
enum class Direction { Output, Input };
enum class PerformanceMode { LowLatency };
enum class SharingMode { Shared };
enum class AudioFormat { Float };
enum class ChannelCount { Stereo };
enum class Usage { Media };
inline const char* convertToText(Result) { return "test"; }
class AudioStream;
class AudioStreamDataCallback {
public:
    virtual ~AudioStreamDataCallback() = default;
    virtual DataCallbackResult onAudioReady(AudioStream*,void*,int32_t) = 0;
};
class AudioStreamErrorCallback {
public:
    virtual ~AudioStreamErrorCallback() = default;
    virtual void onErrorAfterClose(AudioStream*,Result) = 0;
};
struct SizeResult {
    explicit operator bool() const { return true; }
    int value() const { return 192; }
    Result error() const { return Result::OK; }
};
struct XRunResult {
    int count;
    explicit operator bool() const { return count >= 0; }
    int value() const { return count; }
};
class AudioStream {
public:
    int xruns = 0; // test knob; negative means "unsupported"
    XRunResult getXRunCount() const { return {xruns}; }
    int getSampleRate() const { return 48000; }
    int getFramesPerBurst() const { return 192; }
    int getBufferCapacityInFrames() const { return 4096; }
    SizeResult setBufferSizeInFrames(int) { return {}; }
    Result start() { return Result::OK; }
    Result stop() { return Result::OK; }
    Result requestStart() { return Result::OK; }
    Result requestStop() { return Result::OK; }
    Result close() { return Result::OK; }
};
using ManagedStream = std::shared_ptr<AudioStream>;
class AudioStreamBuilder {
public:
    void setDirection(Direction) {}
    void setPerformanceMode(PerformanceMode) {}
    void setSharingMode(SharingMode) {}
    void setFormat(AudioFormat) {}
    void setChannelCount(ChannelCount) {}
    void setChannelCount(int) {}
    void setUsage(Usage) {}
    void setDataCallback(AudioStreamDataCallback*) {}
    void setErrorCallback(AudioStreamErrorCallback*) {}
    Result openManagedStream(ManagedStream& stream) {
        stream = std::make_shared<AudioStream>(); return Result::OK;
    }
};
}
"""
log = r"""
#pragma once
#define ANDROID_LOG_INFO 1
#define ANDROID_LOG_WARN 2
#define ANDROID_LOG_ERROR 3
inline int __android_log_print(int, const char*, const char*, ...) { return 0; }
"""

tests = r"""
#include "audio_engine.h"
#include "wav_writer.h"
#include <algorithm>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <limits>
#include <stdexcept>
#include <sys/resource.h>
void check(bool value, const char* message) {
    if (!value) throw std::runtime_error(message);
}
std::vector<float> read(const std::string& path) {
    std::ifstream file(path, std::ios::binary);
    std::vector<char> bytes((std::istreambuf_iterator<char>(file)), {});
    check(bytes.size() >= 56, "WAV contains a complete header");
    check(std::memcmp(bytes.data(), "RIFF", 4)==0, "RIFF tag");
    check(bytes[20]==3 && bytes[22]==2 && bytes[34]==32, "stereo float32 WAV");
    check(std::memcmp(bytes.data()+36, "fact", 4)==0, "float WAV sample-count chunk");
    uint32_t dataSize;
    std::memcpy(&dataSize, bytes.data()+52, 4);
    check(dataSize+56==bytes.size(), "finalized WAV length");
    uint32_t riffSize, frameCount, sampleRate;
    std::memcpy(&riffSize, bytes.data()+4, 4);
    std::memcpy(&frameCount, bytes.data()+44, 4);
    std::memcpy(&sampleRate, bytes.data()+24, 4);
    check(riffSize+8==bytes.size() && frameCount==dataSize/8, "RIFF and fact chunk lengths");
    check(sampleRate==48000 && bytes[32]==8, "sample rate and frame alignment");
    std::vector<float> data(dataSize/4);
    std::memcpy(data.data(), bytes.data()+56, dataSize);
    return data;
}
void checkPcm(const std::string& path, const std::vector<float>& reference,
              bool dithered=false) {
    std::ifstream file(path, std::ios::binary);
    std::vector<char> bytes((std::istreambuf_iterator<char>(file)), {});
    check(bytes.size()==44+reference.size()*2, "PCM duration matches buffered export exactly");
    check(std::memcmp(bytes.data(), "RIFF", 4)==0, "PCM RIFF tag");
    check(bytes[20]==1 && bytes[22]==2 && bytes[34]==16, "stereo 16-bit PCM");
    check(std::memcmp(bytes.data()+36, "data", 4)==0, "PCM data chunk");
    uint32_t riffSize, dataSize, sampleRate;
    std::memcpy(&riffSize, bytes.data()+4, 4);
    std::memcpy(&dataSize, bytes.data()+40, 4);
    std::memcpy(&sampleRate, bytes.data()+24, 4);
    if (riffSize+8!=bytes.size() || dataSize!=reference.size()*2) {
        throw std::runtime_error("PCM sizes: RIFF="+std::to_string(riffSize)
            +" data="+std::to_string(dataSize)+" bytes="+std::to_string(bytes.size())
            +" samples="+std::to_string(reference.size()));
    }
    check(sampleRate==48000 && bytes[32]==4, "PCM sample rate and frame alignment");
    for (size_t i=0;i<reference.size();++i) {
        const auto lo=static_cast<uint8_t>(bytes[44+i*2]);
        const auto hi=static_cast<uint8_t>(bytes[45+i*2]);
        const int16_t actual=static_cast<int16_t>(lo | (hi<<8));
        const double scaled=std::clamp(static_cast<double>(reference[i]), -1.0, 1.0)*32767.0;
        if (dithered && reference[i]!=0.0f) {
            check(std::abs(actual-scaled)<=1.5, "dithered PCM stays within 1.5 LSB of the mix");
            continue;
        }
        const int16_t expected=static_cast<int16_t>(scaled);
        check(actual==expected, "PCM samples match existing WAV encoder exactly");
    }
}
void checkPcm24(const std::string& path, const std::vector<float>& reference) {
    std::ifstream file(path, std::ios::binary);
    std::vector<char> bytes((std::istreambuf_iterator<char>(file)), {});
    check(bytes.size()==44+reference.size()*3, "24-bit duration matches buffered export");
    check(bytes[20]==1 && bytes[22]==2 && bytes[34]==24, "stereo 24-bit PCM");
    uint32_t riffSize, dataSize, byteRate;
    std::memcpy(&riffSize, bytes.data()+4, 4);
    std::memcpy(&byteRate, bytes.data()+28, 4);
    std::memcpy(&dataSize, bytes.data()+40, 4);
    check(riffSize+8==bytes.size() && dataSize==reference.size()*3, "24-bit sizes");
    check(byteRate==48000*6 && bytes[32]==6, "24-bit byte rate and frame alignment");
    for (size_t i=0;i<reference.size();++i) {
        const auto* p=reinterpret_cast<const uint8_t*>(bytes.data()+44+i*3);
        int32_t actual=p[0] | (p[1]<<8) | (p[2]<<16);
        if (actual & 0x800000) actual-=0x1000000;
        const double scaled=std::clamp(static_cast<double>(reference[i]), -1.0, 1.0)*8388607.0;
        check(actual==static_cast<int32_t>(std::floor(scaled+.5)), "24-bit samples round to nearest");
    }
}
std::unique_ptr<AudioEngine> make(bool alteredMaster, bool flags, bool sidechain=true) {
    auto engine = std::make_unique<AudioEngine>();
    check(engine->open(), "test stream opened");
    engine->setMasterLimiterEnabled(alteredMaster);
    engine->setMasterVolumeLinear(alteredMaster ? .01f : 1);
    if (alteredMaster) {
        engine->setMasterInsertEffect(0,3,1);
        engine->setMasterDistortionParams(0,1,.1,1);
    }
    std::vector<int> routing(16);
    routing[0]=3; routing[1]=3;
    engine->setSendRouting(routing);
    engine->setTrackInsertEffect(2,0,7,1);
    engine->setTrackInsertMix(2,0,0,1);
    engine->setTrackEqParams(2,0,.2,.3,-.1,.2,.3,.1,.4);
    engine->setTrackInsertEffect(13,0,1,.3);
    engine->setTrackInsertMix(13,0,0,.3);
    engine->setTrackDelayParams(13,0,700,.4,0,false);
    if (sidechain) {
        engine->setTrackInsertEffect(3,0,10,1);
        engine->setTrackInsertMix(3,0,0,1);
        engine->setTrackSidechainParams(3,0,0,.1,.9,.01,.1);
    }
    if (flags) {
        engine->queueMixerCommands({0,1,1,0, 1,2,1,0, 2,3,1,0, 3,2,1,0, 4,2,1,0});
        float silent[192*2]{};
        oboe::AudioStream stream;
        engine->onAudioReady(&stream,silent,192);
    }
    QueuedPlaybackRow row;
    row.lineSamples=4800;
    row.rowData.resize(16*4);
    for (int t=0;t<16;++t) {
        row.rowData[t*4]=-1;row.rowData[t*4+1]=-1;row.rowData[t*4+2]=128;
    }
    row.rowData[0]=48;row.rowData[1]=200;
    row.rowData[4]=55;row.rowData[5]=180;
    row.rowData[12]=72;row.rowData[13]=200;
    row.sendRoutingCommandData={3,14,50};
    if (flags) row.mixerCommandData={1,2,1,0, 3,2,1,0, 4,2,1,0};
    engine->enqueuePlaybackRow(row);
    return engine;
}
double energy(const std::vector<float>& audio) {
    double sum=0;
    for(float sample:audio) {
        check(std::isfinite(sample), "finite stem audio");
        sum+=sample*sample;
    }
    return sum;
}
std::vector<int> voiceRow(int note, int type=0) {
    std::vector<int> data(16*49, 0);
    for (int t=0;t<16;++t) {
        const int b=t*49, p=b+5;
        data[b]=t==0 ? note : -1;
        data[b+1]=255;data[b+2]=128;
        data[b+4]=t==0 ? type : 0;
        data[p]=128;data[p+1]=255;data[p+6]=255;data[p+8]=128;
        data[p+11]=255;data[p+14]=255;data[p+20]=255;
        data[p+23]=data[p+27]=128;
        data[p+31]=data[p+32]=data[p+33]=2;
        data[p+38]=255;
    }
    return data;
}
double renderVoice(AudioEngine& engine, int blocks=100) {
    oboe::AudioStream stream;
    std::vector<float> buffer(192*2);
    double sum=0;
    for (int b=0;b<blocks;++b) {
        engine.onAudioReady(&stream,buffer.data(),192);
        sum+=energy(buffer);
    }
    return sum;
}
std::unique_ptr<AudioEngine> voiceEngine() {
    auto engine=std::make_unique<AudioEngine>();
    check(engine->open(), "voice test stream opened");
    engine->setMasterLimiterEnabled(false);
    return engine;
}
void checkVoiceRecovery() {
    auto engine=voiceEngine();
    engine->triggerRow(voiceRow(60));
    check(renderVoice(*engine)>1, "fresh synth sounds");
    engine->triggerRow(voiceRow(64));
    check(engine->getVoiceEnvelopeStage(0)==4, "audible retrigger keeps anti-click release");
    engine->triggerRow(voiceRow(67));
    check(renderVoice(*engine)>1 && engine->isVoicePlaying(0), "audible synth retriggers");
    auto changedWave=voiceRow(60);
    changedWave[3]=2;
    engine->triggerRow(changedWave);
    check(renderVoice(*engine)>1, "waveform change with retrigger remains audible");
    engine->triggerRow(voiceRow(-2));
    renderVoice(*engine);
    check(!engine->isVoicePlaying(0), "synth release completes");
    engine->triggerRow(voiceRow(67));
    check(renderVoice(*engine)>1, "synth restarts after release");

    std::vector<int> mask(16,0);mask[0]=1;
    engine=voiceEngine();
    engine->killVoices(mask);
    engine->triggerRow(voiceRow(60));
    check(renderVoice(*engine)>1, "idle kill cannot deadlock synth");

    engine=voiceEngine();
    engine->triggerRow(voiceRow(-2,1));
    engine->killVoices(mask);
    engine->triggerRow(voiceRow(60));
    check(renderVoice(*engine)>1, "sampler preview cleanup cannot deadlock synth");

    engine=voiceEngine();
    engine->triggerRow(voiceRow(60,3));
    check(renderVoice(*engine,1250)>.01, "drum control sounds");
    check(renderVoice(*engine)==0, "drum has finished");
    engine->triggerRow(voiceRow(60));
    check(renderVoice(*engine)>1, "finished drum cannot deadlock synth");

    engine=voiceEngine();
    engine->triggerRow(voiceRow(60,4));
    check(renderVoice(*engine)==0, "empty instrument is silent");
    engine->triggerRow(voiceRow(60));
    check(renderVoice(*engine)>1, "synth starts after empty slot");
    engine->triggerRow(voiceRow(64,4));
    check(renderVoice(*engine)==0, "empty slot cannot keep previous synth sounding");
    engine->triggerRow(voiceRow(67));
    check(renderVoice(*engine)>1, "synth recovers after switching through empty slot");
    engine->stop();
    renderVoice(*engine);
    engine->triggerRow(voiceRow(72));
    check(renderVoice(*engine)>1, "stop and replay remain audible");
    engine=voiceEngine();
    engine->stop();
    engine->triggerRow(voiceRow(60));
    check(renderVoice(*engine)>1, "stopping an idle engine cannot deadlock synth");
    std::cout << "All synth recovery, retrigger and empty-instrument checks passed\n";
}
void checkSamplerLoopAttack(const std::string& dir) {
    const auto path=dir+"/sampler-attack.wav";
    std::vector<float> sample(480000,.25f);
    WavWriter writer(path,48000,WavWriter::Format::Pcm16);
    writer.append(sample.data(),sample.data(),sample.size());writer.finish();
    for (int loopMode : {0,1,2}) {
        // OFF may finish before the next pass, or still be releasing there.
        for (int release : {-1,0,255}) {
            for (int attack : {0,128}) {
                auto engine=voiceEngine();
                check(engine->setSamplerSample(0,path), "attack test sample loaded");
                QueuedPlaybackRow note;
                note.lineSamples=24000;note.rowData=voiceRow(60,1);
                note.rowData[5+9]=attack;
                note.rowData[5+12]=std::max(0,release);
                note.rowData[5+16]=255;
                note.rowData[5+18]=loopMode;
                note.rowData[5+38]=5; // Internal sample loops wrap during the attack.
                auto end=note;
                end.rowData[0]=release<0 ? -1 : -2;
                engine->enqueuePlaybackRow(note);
                engine->enqueuePlaybackRow(end);
                engine->setQueuedPlaybackLooping(true);
                engine->start();
                oboe::AudioStream stream;
                std::vector<float> audio(144000*2);
                for (int frame=0;frame<144000;frame+=192) {
                    engine->onAudioReady(&stream,audio.data()+frame*2,192);
                }
                auto windowEnergy=[&](int start) {
                    double sum=0;
                    for (int f=start;f<start+480;++f) {
                        sum+=audio[f*2]*audio[f*2]+audio[f*2+1]*audio[f*2+1];
                    }
                    return sum;
                };
                // The first row lasts 0.5 s; measure full level before OFF.
                const double full=windowEnergy(23000);
                check(full>.01, "sampler reaches audible level before OFF");
                for (int pass=0;pass<3;++pass) {
                    const double ratio=windowEnergy(pass*48000+480)/full;
                    const std::string context=" (mode="+std::to_string(loopMode)
                        +", release="+std::to_string(release)+", attack="+std::to_string(attack)
                        +", pass="+std::to_string(pass)+", ratio="+std::to_string(ratio)+")";
                    if (attack>0) {
                        check(ratio>.0002 && ratio<.003,
                              ("every pattern pass restarts the configured sampler attack, including after OFF"+context).c_str());
                    } else {
                        check(ratio>.95 && ratio<1.05,
                              ("zero-attack sampler stays immediate on every pattern pass"+context).c_str());
                    }
                }
                if (release<0 && attack>0) {
                    note.rowData[0]=-1;
                    engine->beginPendingRows();
                    engine->appendPendingRow(note);
                    engine->appendPendingRow(end);
                    renderVoice(*engine,250);
                    const double heldRatio=renderVoice(*engine,5)/(2*windowEnergy(36000));
                    check(heldRatio>.95 && heldRatio<1.05,
                          "hold rows across pattern loops keep the existing sampler envelope");
                }
            }
        }
    }
    std::cout << "All sampler pattern-loop attack and OFF checks passed\n";
}
std::vector<uint8_t> wavFmt(int tag, int channels, int bits, bool extensible) {
    std::vector<uint8_t> fmt(extensible ? 40 : 16, 0);
    auto put=[&](size_t at, uint32_t value, int size) {
        for (int i=0;i<size;++i) fmt[at+i]=(value>>(8*i))&255;
    };
    put(0,extensible ? 0xFFFE : tag,2);put(2,channels,2);put(4,48000,4);
    put(8,48000*channels*bits/8,4);put(12,channels*bits/8,2);put(14,bits,2);
    if (extensible) {
        const uint8_t guidTail[14]={0,0,0,0,0x10,0,0x80,0,0,0xAA,0,0x38,0x9B,0x71};
        put(16,22,2);put(18,bits,2);put(20,channels==2 ? 3 : 4,4);put(24,tag,2);
        std::copy(guidTail,guidTail+14,fmt.begin()+26);
    }
    return fmt;
}
// Writes 16-bit values left-justified in 16/24/32-bit integers, or as float.
void writeWav(const std::string& path, const std::vector<uint8_t>& fmt,
              const std::vector<int>& values, int tag, int channels, int bits) {
    std::vector<uint8_t> data;
    for (int value : values) {
        uint32_t raw=static_cast<uint32_t>(value)<<(bits-16);
        if (tag==3) { const float f=value/32768.0f; std::memcpy(&raw,&f,4); }
        for (int c=0;c<channels;++c)
            for (int i=0;i<bits/8;++i) data.push_back((raw>>(8*i))&255);
    }
    std::vector<uint8_t> file;
    auto chunk=[&](const char* id, uint32_t size) {
        file.insert(file.end(),id,id+4);
        for (int i=0;i<4;++i) file.push_back((size>>(8*i))&255);
    };
    chunk("RIFF",20+fmt.size()+data.size());
    const char* wave="WAVE";
    file.insert(file.end(),wave,wave+4);
    chunk("fmt ",fmt.size());file.insert(file.end(),fmt.begin(),fmt.end());
    chunk("data",data.size());file.insert(file.end(),data.begin(),data.end());
    std::ofstream(path,std::ios::binary).write(
        reinterpret_cast<const char*>(file.data()),file.size());
}
void checkSamplerWavFormats(const std::string& dir) {
    // Every encoding stores these values exactly, so playback must be identical.
    std::vector<int> values(4800);
    for (size_t i=0;i<values.size();++i) values[i]=std::lround(12000*std::sin(i*.05));
    values[1]=-32768;values[2]=32767;
    auto render=[&](const std::string& name, int tag, int channels, int bits, bool extensible) {
        const auto path=dir+"/"+name;
        writeWav(path,wavFmt(tag,channels,bits,extensible),values,tag,channels,bits);
        auto engine=voiceEngine();
        check(engine->setSamplerSample(0,path), ("sampler loads "+name).c_str());
        QueuedPlaybackRow row;
        row.lineSamples=48000;row.rowData=voiceRow(60,1);
        row.rowData[5+16]=255;
        engine->enqueuePlaybackRow(row);
        int rate;
        return engine->renderOffline(rate,0);
    };
    const auto reference=render("pcm16.wav",1,1,16,false);
    check(energy(reference)>.01, "16-bit reference sample is audible");
    check(render("ext-pcm24-stereo.wav",1,2,24,true)==reference,
          "extensible 24-bit stereo WAV plays like the 16-bit original");
    check(render("ext-float32.wav",3,1,32,true)==reference,
          "extensible float WAV plays like the 16-bit original");
    check(render("pcm32.wav",1,1,32,false)==reference,
          "32-bit integer WAV plays like the 16-bit original");
    auto engine=voiceEngine();
    writeWav(dir+"/ext-adpcm.wav",wavFmt(2,1,16,true),values,2,1,16);
    check(!engine->setSamplerSample(0,dir+"/ext-adpcm.wav"),
          "extensible WAV with an unsupported SubFormat is rejected");
    writeWav(dir+"/short-ext.wav",wavFmt(0xFFFE,1,16,false),values,1,1,16);
    check(!engine->setSamplerSample(0,dir+"/short-ext.wav"),
          "extensible tag without a SubFormat is rejected");
    std::cout << "All sampler WAV format checks passed\n";
}
void checkLiveCallback() {
    auto engine=voiceEngine();
    oboe::AudioStream a, b;
    std::vector<float> out(5000*2, 1.0f);
    auto call=[&](oboe::AudioStream& s, int frames) {
        engine->onAudioReady(&s, out.data(), frames);
    };
    a.xruns=-1; call(a,192);
    check(engine->getXRunCount()==-1, "glitch count unsupported until the stream reports one");
    a.xruns=0; call(a,192);
    check(engine->getXRunCount()==0, "glitch count starts at zero");
    a.xruns=3; call(a,192); call(a,192);
    check(engine->getXRunCount()==3, "glitches counted once");
    b.xruns=2; call(b,192);
    check(engine->getXRunCount()==5, "rebuilt stream adds to the total");
    engine->resetXRunCount(); b.xruns=4; call(b,192);
    check(engine->getXRunCount()==2, "reset counts only new glitches");
    // Callbacks bigger than the pre-allocated block are rendered in pieces.
    call(a,5000);
    bool clean=true;
    for (float v : out) clean=clean && std::isfinite(v) && std::abs(v)<=1.0f;
    check(clean, "oversized callback renders finite audio in every frame");
    std::cout << "Glitch counter and chunked callback checks passed\n";
}
void checkMaximizer() {
    auto peakOf=[](const std::vector<float>& a) {
        float p=0; for (float v : a) p=std::max(p,std::abs(v)); return p;
    };
    auto withMaximizer=[](float gain, float ceiling, float release) {
        auto engine=make(false,false,false);
        engine->setMasterInsertEffect(1,12,1);
        engine->setMasterInsertMix(1,0,1);
        engine->setMasterMaximizerParams(1,gain,ceiling,release);
        int rate;
        return engine->renderOffline(rate,0);
    };
    int rate;
    const auto ref=make(false,false,false)->renderOffline(rate,0);
    check(peakOf(ref)>.05f && peakOf(ref)<1.0f, "maximizer reference is audible and unclipped");

    // 0 dB gain under a 0 dBFS ceiling: only the look-ahead delay remains.
    const auto flat=withMaximizer(0,1,.5f);
    const int look=InsertEffect::kMxLookahead-1; // an N-slot ring delays by N-1
    bool delayedCopy=flat.size()==ref.size();
    for (int c=0;c<look*2 && delayedCopy;++c) delayedCopy=flat[c]==0.0f;
    for (size_t i=0;i+look*2<ref.size() && delayedCopy;++i) delayedCopy=flat[i+look*2]==ref[i];
    check(delayedCopy, "maximizer at 0 dB is a clean look-ahead delay");

    // +24 dB into a -6 dBFS ceiling: much louder, never above the ceiling.
    const auto loud=withMaximizer(1,.5f,.5f);
    const float ceiling=std::pow(10.0f,-6.0f/20.0f);
    check(peakOf(loud)<=ceiling+1e-6f, "maximizer output never exceeds the ceiling");
    check(energy(loud)>energy(ref)*2, "maximizer makes quiet material louder");
    check(withMaximizer(1,.5f,0)!=loud, "release setting changes the result");
    std::cout << "Maximizer ceiling, gain and transparency checks passed\n";
}
void checkPhaser() {
    auto peakOf=[](const std::vector<float>& a) {
        float p=0; for (float v : a) p=std::max(p,std::abs(v)); return p;
    };
    auto withPhaser=[](float dry, float wet, float feedback, int stereo) {
        auto engine=make(false,false,false);
        engine->setMasterInsertEffect(1,13,wet);
        engine->setMasterInsertMix(1,dry,wet);
        engine->setMasterPhaserParams(1,.6f,1,.4f,feedback,stereo);
        int rate;
        return engine->renderOffline(rate,0);
    };
    int rate;
    const auto ref=make(false,false,false)->renderOffline(rate,0);
    check(withPhaser(1,0,0,0)==ref, "phaser with wet 0 and dry 1 is transparent");

    // All-pass stages keep the level; mixing them with dry carves notches.
    const double wetOnly=energy(withPhaser(0,1,0,0));
    check(wetOnly>energy(ref)*.7 && wetOnly<energy(ref)*1.3, "phaser wet path keeps the level");
    const auto mixed=withPhaser(.5f,.5f,0,0);
    check(mixed!=ref && energy(mixed)<energy(ref)*.95, "phaser mix carves notches");
    check(withPhaser(.5f,.5f,0,1)!=mixed, "stereo mode changes the result");
    check(withPhaser(.5f,.5f,0,0)==mixed, "phaser renders are deterministic");

    for (float fb : {-1.0f, 1.0f}) {
        const auto res=withPhaser(.5f,.5f,fb,1);
        bool finite=true;
        for (float v : res) finite=finite && std::isfinite(v);
        check(finite && peakOf(res)<peakOf(ref)*6, "full phaser feedback stays finite and bounded");
        check(res!=mixed, "feedback changes the result");
    }
    std::cout << "Phaser transparency, notch and feedback checks passed\n";
}
void checkMixerSends() {
    // make(): T01/T02 feed CH03; T04 plays with an SN command to CH14 (50%).
    auto render=[](std::vector<float> levels, std::vector<int> routing={}) {
        auto engine=make(false,false,false);
        if (!routing.empty()) engine->setSendRouting(routing);
        engine->setSendLevels(levels);
        int rate;
        return engine->renderOffline(rate,0);
    };
    auto levelsFor=[](int track, int k, float v) {
        std::vector<float> l(16*3, 0.0f);
        l[track*3+k]=v;
        return l;
    };
    int rate;
    const auto ref=make(false,false,false)->renderOffline(rate,0);
    check(render(std::vector<float>(48,0.0f))==ref, "zero mixer sends leave the mix unchanged");

    // T04 -> CH16 adds a wet copy on top of the untouched dry signal.
    const auto full=render(levelsFor(3,2,1));
    const auto half=render(levelsFor(3,2,.5f));
    check(full.size()==ref.size() && half.size()==ref.size(), "send renders keep the length");
    check(energy(full)>energy(ref)*1.1, "mixer send adds the return signal");
    double maxErr=0;
    for (size_t i=0;i<ref.size();++i) {
        maxErr=std::max(maxErr, std::abs((full[i]-ref[i])-2.0*(half[i]-ref[i])));
    }
    check(maxErr<1e-4, "send amount scales the parallel copy");

    check(render(levelsFor(3,0,1))==ref, "an SN command to the same channel replaces the mixer send");

    std::vector<int> toSixteen(16);
    toSixteen[0]=16; toSixteen[1]=3;
    const auto routed=render(std::vector<float>(48,0.0f), toSixteen);
    check(render(levelsFor(0,2,1), toSixteen)==routed, "a full reroute to the channel ignores its send");
    check(render(levelsFor(15,2,1))==ref, "a return channel cannot send to itself");

    std::vector<float> junk(48, std::numeric_limits<float>::quiet_NaN());
    junk[3*3+2]=5;
    check(render(junk)==full, "send levels are clamped and non-finite values ignored");
    std::cout << "Mixer send checks passed\n";
}
int main(int argc, char** argv) {
    checkVoiceRecovery();
    checkMixerSends();
    const std::string dir=argv[1];
    checkMaximizer();
    checkPhaser();
    checkSamplerLoopAttack(dir);
    checkSamplerWavFormats(dir);
    checkLiveCallback();
    for (bool master : {false, true}) {
        for (int tail : {0, 1, 6}) {
            auto buffered=make(master,false);
            auto streamed=make(master,false);
            int rate;
            const auto expected=buffered->renderOffline(rate,tail);
            const auto path=dir+"/master.wav";
            check(streamed->renderOffline(rate,tail,{},path).empty(),
                  "master WAV streams instead of returning whole-song audio");
            checkPcm(path,expected,true);
        }
    }
    {
        auto buffered=make(true,false), as24=make(true,false), as32=make(true,false);
        int rate;
        const auto expected=buffered->renderOffline(rate,6);
        check(energy(expected)>0, "bit-depth reference is audible");
        as24->renderOffline(rate,6,{},dir+"/master24.wav",24);
        checkPcm24(dir+"/master24.wav",expected);
        as32->renderOffline(rate,6,{},dir+"/master32.wav",32);
        check(read(dir+"/master32.wav")==expected, "32-bit float master matches the mix exactly");
        std::vector<std::string> stemPaths(16);
        stemPaths[3]=dir+"/lead16.wav";
        auto stems16=make(true,true);
        stems16->renderOffline(rate,6,stemPaths,{},16);
        std::ifstream stem(stemPaths[3], std::ios::binary);
        std::vector<char> header(44);
        stem.read(header.data(),44);
        check(header[20]==1 && header[32]==4 && header[34]==16, "16-bit stems use PCM");
        bool failed=false;
        try { make(false,false)->renderOffline(rate,6,{},dir+"/bad.wav",8); }
        catch(const std::invalid_argument&) { failed=true; }
        check(failed && !std::filesystem::exists(dir+"/bad.wav"), "unsupported bit depth rejected");
    }
    {
        const std::vector<float> values={2,-3,.5f,-.25f,0,1e-7f,-1,1};
        WavWriter w(dir+"/pcm24.wav",48000,WavWriter::Format::Pcm24);
        w.appendInterleaved(values.data(),4);w.finish();
        checkPcm24(dir+"/pcm24.wav",values);
    }
    {
        auto buffered=voiceEngine(), streamed=voiceEngine();
        QueuedPlaybackRow silent;
        silent.lineSamples=4800;silent.rowData={-1,-1,128,0};
        buffered->enqueuePlaybackRow(silent);streamed->enqueuePlaybackRow(silent);
        int rate;
        const auto expected=buffered->renderOffline(rate,6);
        streamed->renderOffline(rate,6,{},dir+"/silent.wav");
        checkPcm(dir+"/silent.wav",expected,true);
        check(expected.size()<48000*2, "quiet tail stops early as before");
    }
    {
        std::vector<float> sample(4800);
        for (size_t i=0;i<sample.size();++i) sample[i]=.4f*std::sin(i*.05f);
        const auto samplePath=dir+"/sample.wav";
        WavWriter writer(samplePath,48000,WavWriter::Format::Pcm16);
        writer.append(sample.data(),sample.data(),sample.size());writer.finish();
        auto buffered=voiceEngine(), streamed=voiceEngine();
        check(buffered->setSamplerSample(0,samplePath) &&
              streamed->setSamplerSample(0,samplePath), "sample loaded into both engines");
        QueuedPlaybackRow row;
        row.lineSamples=48000;row.rowData=voiceRow(60,1);
        row.rowData[5+16]=255; // Sampler end region, unlike synth LFO depth.
        buffered->enqueuePlaybackRow(row);streamed->enqueuePlaybackRow(row);
        int rate;
        const auto expected=buffered->renderOffline(rate,6);
        check(energy(expected)>.01, "sampler reference is audible");
        streamed->renderOffline(rate,6,{},dir+"/sampler-master.wav");
        checkPcm(dir+"/sampler-master.wav",expected,true);
    }
    {
        auto engine=make(false,false);
        int rate;
        bool failed=false;
        try { engine->renderOffline(rate,6,{},dir+"/missing/master.wav"); }
        catch(const std::exception&) { failed=true; }
        check(failed, "master write failure reported");
        check(engine->renderOffline(rate,6,{},dir+"/recovered.wav").empty(),
              "master write failure releases render ownership");
        engine=make(false,false);
        QueuedPlaybackRow tooLong;
        tooLong.lineSamples=48000*60*21;tooLong.rowData={-1,-1,128,0};
        engine->enqueuePlaybackRow(tooLong);
        failed=false;
        try { engine->renderOffline(rate,6,{},dir+"/too-long.wav"); }
        catch(const std::exception&) { failed=true; }
        check(failed && !std::filesystem::exists(dir+"/too-long.wav"),
              "overlength master rejected before rendering or creating a file");
        engine=make(false,false);
        failed=false;
        try { engine->renderOffline(rate,6,{},"/dev/full"); }
        catch(const std::exception&) { failed=true; }
        check(failed, "master disk-full failure reported");
        engine->clearQueuedPlaybackRows();
        QueuedPlaybackRow retry;
        retry.lineSamples=4800;retry.rowData={60,200,128,0};
        engine->enqueuePlaybackRow(retry);
        engine->renderOffline(rate,0,{},dir+"/disk-full-retry.wav");
        check(std::filesystem::file_size(dir+"/disk-full-retry.wav")>44,
              "mid-render disk failure leaves engine stopped and reusable");
    }
    {
        auto engine=voiceEngine();
        QueuedPlaybackRow longSong;
        longSong.lineSamples=48000*240;longSong.rowData={-1,-1,128,0};
        engine->enqueuePlaybackRow(longSong);
        rusage before{}, after{};
        check(getrusage(RUSAGE_SELF,&before)==0, "read initial memory usage");
        int rate;
        const auto path=dir+"/four-minutes.wav";
        check(engine->renderOffline(rate,0,{},path).empty(), "long master does not return audio");
        check(getrusage(RUSAGE_SELF,&after)==0, "read final memory usage");
        check(std::filesystem::file_size(path)==44+uint64_t(48000)*240*4,
              "four-minute WAV has exact duration without truncation");
        check(after.ru_maxrss-before.ru_maxrss<16*1024, "long export peak memory growth stays below 16 MiB");
        std::cout << "Four-minute export peak RSS growth: "
                  << after.ru_maxrss-before.ru_maxrss << " KiB\n";
    }
    std::vector<std::string> paths(16);
    paths[2]=dir+"/group.wav";paths[3]=dir+"/lead.wav";paths[13]=dir+"/return.wav";
    auto stems=make(true,true);
    int rate;
    const auto empty=stems->renderOffline(rate,6,paths);
    check(empty.empty() && rate==48000, "streamed rather than buffered stems");
    const auto group=read(paths[2]), lead=read(paths[3]), send=read(paths[13]);
    check(group.size()==lead.size() && lead.size()==send.size(), "common start and duration");
    check(energy(group)>1 && energy(lead)>1 && energy(send)>0, "muted sources buses and aux return audible");
    check(send[0]==0, "delay return preserves initial silence");
    check(group.back()==0 && lead.back()==0 && send.back()==0, "common tail fade");
    auto reference=make(false,false);
    const auto mix=reference->renderOffline(rate,6);
    check(mix.size()==group.size(), "same offline renderer length");
    float error=0;
    for(size_t i=0;i<mix.size();++i) error=std::max(error,std::abs(mix[i]-(group[i]+lead[i]+send[i])));
    check(error<1e-5, "stems sum to unmastered mix with routing inserts sidechain and aux");

    auto noDuck=make(false,false,false);
    auto dryPaths=paths;
    dryPaths[2]=dir+"/drygroup.wav";dryPaths[3]=dir+"/unducked.wav";dryPaths[13]=dir+"/dryreturn.wav";
    noDuck->renderOffline(rate,6,dryPaths);
    check(energy(read(dryPaths[3]))>energy(lead)*1.1, "sidechain remains active in stems");

    QueuedPlaybackRow again;
    again.lineSamples=4800;again.rowData={60,200,128,0};
    stems->clearQueuedPlaybackRows();stems->enqueuePlaybackRow(again);
    const auto muted=stems->renderOffline(rate,0);
    check(energy(muted)==0, "original master mute and mixer flags preserved");
    stems->queueMixerCommands({0,1,0,0});
    stems->clearQueuedPlaybackRows();stems->enqueuePlaybackRow(again);
    check(energy(stems->renderOffline(rate,0))==0, "track mute and solo preserved independently of master mute");

    auto invalid=make(false,false);
    auto invalidPaths=paths;invalidPaths[0]=dir+"/wrong.wav";
    bool failed=false;
    try { invalid->renderOffline(rate,6,invalidPaths); } catch(const std::exception&) { failed=true; }
    check(failed, "reject routed source exported as master bus");
    invalid->renderOffline(rate,6,paths);
    check(energy(read(paths[2]))>1, "failed export releases renderer ownership");

    auto missing=make(false,false);
    auto missingPaths=paths;missingPaths[2]=dir+"/missing/file.wav";
    failed=false;
    try { missing->renderOffline(rate,6,missingPaths); } catch(const std::exception&) { failed=true; }
    check(failed, "disk write failure reported");
    missing->renderOffline(rate,6,paths);

    const std::string headroom=dir+"/headroom.wav";
    WavWriter writer(headroom,48000);
    float l[]={2,-2,.1f},r[]={-3,3,.2f};
    writer.append(l,r,3);writer.finish();
    const auto floats=read(headroom);
    check(floats[0]==2 && floats[1]==-3, "float WAV preserves unclipped headroom");
    failed=false;
    try {
        WavWriter full("/dev/full",48000);
        full.append(l,r,3);full.finish();
    } catch(const std::exception&) { failed=true; }
    check(failed, "disk-full errors reported when finalizing WAV");
    {
        const std::vector<float> values={2,-3,-2,3,.1f,.2f};
        WavWriter pcm(dir+"/pcm.wav",48000,WavWriter::Format::Pcm16);
        pcm.appendInterleaved(values.data(),3);pcm.finish();
        checkPcm(dir+"/pcm.wav",values);
        failed=false;
        try {
            WavWriter full("/dev/full",48000,WavWriter::Format::Pcm16);
            full.appendInterleaved(values.data(),3);full.finish();
        } catch(const std::exception&) { failed=true; }
        check(failed, "PCM disk-full error reported");
    }
    {
        // A level below one 16-bit step: truncation erases it, dither keeps
        // it on average. Digital silence must stay exactly zero.
        const int n=48000;
        std::vector<float> quiet(n,.4f/32767.0f), silence(n,0.0f);
        auto meanOf=[&](const std::string& path) {
            std::ifstream file(path, std::ios::binary);
            std::vector<char> bytes((std::istreambuf_iterator<char>(file)), {});
            double sum=0; int nonZero=0;
            for (int i=0;i<n*2;++i) {
                const auto lo=static_cast<uint8_t>(bytes[44+i*2]);
                const auto hi=static_cast<uint8_t>(bytes[45+i*2]);
                const int16_t v=static_cast<int16_t>(lo | (hi<<8));
                sum+=v; nonZero+=v!=0;
            }
            return std::make_pair(sum/(n*2), nonZero);
        };
        for (bool dither : {false, true}) {
            WavWriter q(dir+"/quiet.wav",48000,WavWriter::Format::Pcm16,dither);
            q.append(quiet.data(),quiet.data(),n);q.finish();
            const auto [mean,nonZero]=meanOf(dir+"/quiet.wav");
            if (dither) check(std::abs(mean-.4)<.03, "dither preserves sub-LSB level on average");
            else check(nonZero==0, "undithered PCM truncates sub-LSB level to silence");
            WavWriter z(dir+"/zero.wav",48000,WavWriter::Format::Pcm16,dither);
            z.append(silence.data(),silence.data(),n);z.finish();
            check(meanOf(dir+"/zero.wav").second==0, "digital silence stays exactly zero");
        }
    }
    std::cout << "Master streaming matches buffered PCM, processing, tail and fade exactly\n";
    std::cout << "All stem routing, alignment, sidechain, state, errors and WAV checks passed\n";
}
"""

with tempfile.TemporaryDirectory(prefix="stria-native-stems-") as directory:
    directory = Path(directory)
    (directory / "oboe").mkdir()
    (directory / "android").mkdir()
    (directory / "oboe/Oboe.h").write_text(oboe)
    (directory / "android/log.h").write_text(log)
    # libc++ exposes std::sqrtf; host libstdc++ needs this compatibility alias.
    (directory / "host_math.h").write_text("#include <cmath>\nnamespace std { using ::sqrtf; }\n")
    (directory / "test.cpp").write_text(tests)
    executable = directory / "check"
    subprocess.run([
        "clang++", "-std=c++17", "-O1", "-g", "-fsanitize=address,undefined",
        "-fno-omit-frame-pointer", "-fno-sanitize-recover=all",
        "-pthread", "-include", str(directory / "host_math.h"),
        "-I", str(directory), "-I", str(cpp),
        str(directory / "test.cpp"), str(cpp / "audio_engine.cpp"),
        str(cpp / "freeverb.cpp"), "-o", str(executable),
    ], check=True)
    subprocess.run([str(executable), str(directory)], check=True)
    plan_executable = directory / "song-plan-check"
    subprocess.run([
        "clang++", "-std=c++17", "-O1", "-g", "-fsanitize=address,undefined",
        "-fno-omit-frame-pointer", "-fno-sanitize-recover=all",
        "-pthread", "-include", str(directory / "host_math.h"),
        "-I", str(directory), "-I", str(cpp),
        str(root / "test/native/song_plan_queue_test.cpp"), str(cpp / "audio_engine.cpp"),
        str(cpp / "freeverb.cpp"), "-o", str(plan_executable),
    ], check=True)
    subprocess.run([str(plan_executable)], check=True)
