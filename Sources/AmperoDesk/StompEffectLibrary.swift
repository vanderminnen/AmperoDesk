import Foundation

struct StompEffectParam {
    let id: Int
    let name: String
    let type: Int            // 0 knob, 2 selector, 3 switch, 4 EQ slider
    let min: Double
    let max: Double
    let step: Double
    let defaultValue: Double
    let options: [String]
    let unit: String
    let help: String

    var isOption: Bool { !options.isEmpty }
    var isToggle: Bool { options.count == 2 }
    var isKnob: Bool { options.isEmpty }
}

struct StompEffect {
    let code: UInt32
    let name: String
    let module: String
    let group: String
    let history: String
    let params: [StompEffectParam]
}

/// Effect parameter data and history text from Hotone's editor data and the
/// official Ampero II Stomp Effect List (firmware V2.5.0, hotone.com).
enum StompEffectLibrary {
    static func effect(code: UInt32) -> StompEffect? { all[code] }

    /// Catalog index of a module: the category byte of Stomp edit command
    /// 0x01040002 (set the algorithm of a slot). The values marked "seen" came
    /// from the Stomp's own preset dump or the Hotone editor capture. Families
    /// without a sure value return nil and are not offered in the pedal picker.
    static func category(forModule module: String) -> UInt8? {
        switch module.uppercased() {
        case "DYN": return 0        // seen on the Stomp
        case "FREQ", "EQ": return 1 // seen on the Stomp (FREQ)
        case "WAH": return 2
        case "DRV": return 3
        case "AMP": return 4        // seen on the Stomp
        case "CAB": return 6        // seen on the Stomp
        case "IR": return 7         // seen on the Stomp
        case "MOD": return 9        // seen on the Stomp
        case "DLY": return 10       // seen on the Stomp
        case "RVB": return 11       // seen on the Stomp
        case "VOL": return 15
        default: return nil
        }
    }

    /// Modules that the pedal picker can switch to, in the order of the Stomp
    /// catalog: dynamics first, then the signal path to volume. Families
    /// without a sure category byte (Pre Amp, Tone Clone, NAM, FX Loop) are
    /// left out, because the app does not send them yet.
    static let pickerModules = ["DYN", "FREQ", "EQ", "WAH", "DRV", "AMP", "CAB", "IR", "MOD", "DLY", "RVB", "VOL"]

    /// Plain name of a module family, for the pedal picker.
    static func familyTitle(_ module: String) -> String {
        switch module.uppercased() {
        case "DYN": return "Dynamics"
        case "FREQ": return "Filter and pitch"
        case "EQ": return "EQ"
        case "WAH": return "Wah"
        case "DRV": return "Drive and distortion"
        case "AMP": return "Amp"
        case "PRE AMP": return "Pre amp"
        case "CAB": return "Cabinet"
        case "IR": return "IR"
        case "MOD": return "Modulation"
        case "DLY": return "Delay"
        case "RVB": return "Reverb"
        case "VOL": return "Volume"
        case "CLONE": return "Tone clone"
        case "NAM": return "NAM"
        default: return module
        }
    }

    /// Every pedal of the same family as [module], sorted by group, then name.
    static func family(ofModule module: String) -> [StompEffect] {
        let m = module.uppercased()
        return all.values
            .filter { $0.module.uppercased() == m }
            .sorted {
                let g = $0.group.localizedCaseInsensitiveCompare($1.group)
                return g == .orderedSame ? $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending : g == .orderedAscending
            }
    }

    static let all: [UInt32: StompEffect] = parse(raw)

    static func parse(_ raw: String) -> [UInt32: StompEffect] {
        var effects: [UInt32: StompEffect] = [:]
        var paramsByCode: [UInt32: [StompEffectParam]] = [:]
        for line in raw.split(separator: "\n", omittingEmptySubsequences: true) {
            let f = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard f.count >= 2, let code = UInt32(f[1], radix: 16) else { continue }
            if f[0] == "E" {
                guard f.count >= 6 else { continue }
                effects[code] = StompEffect(code: code, name: f[2], module: f[3], group: f[4], history: f[5], params: [])
            } else if f[0] == "P" {
                guard f.count >= 12, let id = Int(f[2]), let type = Int(f[4]),
                      let lo = Double(f[5]), let hi = Double(f[6]), let step = Double(f[7]),
                      let def = Double(f[8]) else { continue }
                let options = f[9].isEmpty ? [] : f[9].split(separator: "|", omittingEmptySubsequences: false).map(String.init)
                let param = StompEffectParam(id: id, name: f[3], type: type, min: lo, max: hi, step: step,
                                             defaultValue: def, options: options, unit: f[10], help: f[11])
                paramsByCode[code, default: []].append(param)
            }
        }
        for (code, params) in paramsByCode {
            if let e = effects[code] {
                effects[code] = StompEffect(code: e.code, name: e.name, module: e.module, group: e.group,
                                            history: e.history, params: params.sorted { $0.id < $1.id })
            }
        }
        return effects
    }

    static let raw = #"""
E	00000000	Comprosso	DYN	Compressor	The Holy Grail of compressor pedals is here. Comprosso is based on the legendary Ross™ Compressor* pedal, which is unarguably the compressor of compressors. We carefully recreated the sonic character to get the same colorful, bouncy, natural compression as the original pedal.
P	00000000	0	Sustain	0	0.0	100.0	1.0	20.0			Controls the compression amount
P	00000000	1	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
E	00000001	Comparoma 4	DYN	Compressor	
P	00000001	0	Sustain	0	0.0	100.0	1.0	20.0			
P	00000001	1	Attack	0	0.0	100.0	1.0	60.0			
P	00000001	2	Output	0	0.0	100.0	1.0	50.0			
P	00000001	3	Clipping	0	0.0	100.0	1.0	10.0			
E	00000002	Blue Sustainer	DYN	Compressor	The Blue Sustainer is based on the legendary 3-knob compressor/sustainer pedal, which produces warm, natural compression with long sustain and some gentle clipping.
P	00000002	0	Sustain	0	0.0	100.0	1.0	20.0			Controls the compression amount
P	00000002	1	Attack	0	0.0	100.0	1.0	60.0			Controls how soon the compressor starts to process the signal
P	00000002	2	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
E	00000003	Squeezer	DYN	Compressor	A compressor effect reduces the dynamic range of your signal and makes your sound much stronger. The Squeezer is a fully-functional compressor with lots of tonal flexibility. A Tone knob is specially designed for further tone shaping.
P	00000003	0	Threshold	0	0.0	100.0	1.0	20.0			Controls the compression trigger level
P	00000003	1	Ratio	0	0.0	100.0	1.0	30.0			Controls the amount of compression when the compressor is triggered
P	00000003	2	Output	0	0.0	100.0	1.0	50.0			Controls the output volume/makeup amount
P	00000003	3	Attack	0	0.0	100.0	1.0	50.0			Controls how soon the compressor starts to process the signal
P	00000003	4	Release	0	0.0	100.0	1.0	50.0			Controls how soon the compressor starts to release the signal level back to normal after the level drops below the threshold
P	00000003	5	Tone	0	0.0	100.0	1.0	50.0			Controls the effect tone
P	00000003	6	Blend	0	0.0	100.0	1.0	50.0			Controls the wet/dry signal ratio Boost
E	0000000A	Affinity Boost	DYN	Boost	The Affinity Boost pumps up that sweet sound you've found in your amp. Based on the famous Xotic® AC Booster* pedal, it serves up a wide ranged sound character with power and sensitivity. Or use it as an overdrive to get a sweet, classic tube-like drive with a "wide open" feel.
P	0000000A	0	Gain	0	0.0	100.0	1.0	20.0			Controls the gain amount
P	0000000A	1	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0000000A	2	Bass	0	0.0	100.0	1.0	50.0			
P	0000000A	3	Treble	0	0.0	100.0	1.0	50.0			
E	0000000B	Beefy Boost	DYN	Boost	If you're going to have a steak, you want it big and juicy. The Beefy Boost is based on the classic Xotic® BB Preamp* pedal. It serves up a wide ranged sound character, giving you a boost of encouraging lows and inspiring highs. Or use it as an overdrive to get a thick, juicy "overdriven steak" with a little compression.
P	0000000B	0	Gain	0	0.0	100.0	1.0	20.0			Controls the distortion amount
P	0000000B	1	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0000000B	2	Bass	0	0.0	100.0	1.0	50.0			
P	0000000B	3	Treble	0	0.0	100.0	1.0	50.0			
E	0000000C	Pristine Boost	DYN	Boost	The Pristine Boost features a unique "no character" character. Based on the famous Xotic® RC Booster* pedal, it offers a super transparent clean boost and a powerful active 2-band EQ so you can maintain your original tonal flavor. Simply put it in your pedal chain, tune up, and leave it on!
P	0000000C	0	Gain	0	0.0	100.0	1.0	20.0			Controls the gain amount
P	0000000C	1	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0000000C	2	Bass	0	0.0	100.0	1.0	50.0			
P	0000000C	3	Treble	0	0.0	100.0	1.0	50.0			
E	0000000E	Forest Boost	DYN	Boost	The Forest Boost is based on the Fortin® Grind* booster pedal, providing a max. +20dB boost amount. It helps tighten up your tone while adding some aggressive edges.
P	0000000E	0	Gain	0	0.0	100.0	1.0	20.0			Controls the effect output/boost amount
E	00000010	Treble Ranger	DYN	Boost	This model is based on one of the world's
P	00000010	0	Gain	0	0.0	100.0	1.0	20.0			Controls the gain amount
E	00000013	Gated Boost	DYN	Boost	Our Gated Boost is designed for modern Dentlemen and metalheads who need huge gain buy not noisy artifacts. A built- in noise gate reduces hum and keeps your palm muting tight. Use the Low Cut knob to get your tone where you want it.
P	00000013	0	Boost	0	0.0	100.0	1.0	50.0			Controls the boost amount
P	00000013	1	Gate	0	0.0	100.0	1.0	20.0			Controls the noise gate threshold
P	00000013	2	Low Cut	0	0.0	100.0	1.0	30.0			Cuts the low frequency signal
E	00000014	Micro Boost	DYN	Boost	The Micro Boost is based on the legendary MXR® M133 Micro Amp* pedal. Providing up to 20dB of gain, the Micro Boost elevates your amp sound without changing its tonal character.
P	00000014	0	Gain	0	0.0	100.0	1.0	30.0			Controls the gain amount
E	00000015	Creamy	DYN	Boost	This is a special tone simulator that simulates the legendary "Woman Tone" created by Eric Clapton during his Cream years. The tone is thick, sustaining, kazoo-like but maintaining note definition and enough attack.
P	00000015	0	Gain	0	0.0	100.0	1.0	30.0			Controls the thickness
E	00000019	FET Boost	DYN	Boost	Based on the legendary FET-based belt clip preamp, this FET boost is a clean volume machine. Use this pedal to get a huge amount of gain without any distortion, tone sculpt with the flexible 2-band EQ. Onboard you'll also find a handy low cut filter for tone shaping and eliminating low frequency feedback.
P	00000019	0	Bass	0	0.0	100.0	1.0	50.0			
P	00000019	1	Treble	0	0.0	100.0	1.0	50.0			
P	00000019	2	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output
P	00000019	3	Low Cut	3	0.0	1.0	1.0	0.0	Off|On		Switches the low cut filter (-6dB/ oct @200Hz) on/off
E	0000001A	Enhancer	DYN	Boost	The Enhancer is based on the Xotic® EP Booster* pedal. This pure booster is the key to unlocking MASTER sounds. With expanded frequency response and increased dynamic range, this pedal enhances the vitality of everything you run into it.
P	0000001A	0	Gain	0	0.0	100.0	1.0	20.0			Controls the effect output/boost amount +3dB: Selects the minimum boost amount from 0dB (off) to +3dB (on)
P	0000001A	1	+3dB	3	0.0	1.0	1.0	1.0	Off|On		
P	0000001A	2	Bright	3	0.0	1.0	1.0	1.0	Off|On		Selects the sound character from vintage (Bright off) to flat (Bright on) Noise Gate
E	0000001B	AI Gate	DYN	Noise Gate	This model is based on the famous ISP® Decimator™* noise gate pedal. Like the original, the extremely easy-to-use noise gate gets you smooth, ripple-free noise tracking and keeps your signal pristine.
P	0000001B	0	Threshold	0	0.0	100.0	1.0	30.0			Controls the gate trigger level
P	0000001B	1	Side Chain	0	0.0	10.0	1.0	0.0			Selects side chain key input source; please set this parameter carefully to match the actual input you're using, or the
E	0000001C	Fast Gate	DYN	Noise Gate	This is a 2-mode noise gate with fast response, which is great for modern Djentlemen and metalheads.
P	0000001C	0	Threshold	0	0.0	100.0	1.0	30.0			Controls the gate trigger level
P	0000001C	1	Mode	2	0.0	1.0	1.0	0.0	I|II		Selects from two modes: I (responds faster)/II (responds smoother)
P	0000001C	2	Side Chain	0	0.0	10.0	1.0	0.0			Selects side chain key input source; please set this parameter carefully to match the actual input you're using, or the
E	0000001D	Custom Gate	DYN	Noise Gate	This is a fully-functional noise gate with detailed control. The individual Attack and Release controls play nice with amps and other pedals.
P	0000001D	0	Threshold	0	0.0	100.0	1.0	30.0			Controls the gate trigger level
P	0000001D	1	Attack	0	0.0	100.0	1.0	25.0			Controls how soon the gate starts to process the signal
P	0000001D	2	Release	0	0.0	100.0	1.0	60.0			Controls the noise fade-out duration time after the level drops below the threshold
P	0000001D	3	Side Chain	0	0.0	10.0	1.0	0.0			Selects side chain key input source; please set this parameter carefully to match the actual input you're using, or the
E	00000021	Smooth Gate	DYN	Noise Gate	This reverse expander-based noise gate eliminates noise smoothly and naturally, while preserving the full sustain and dynamics of your desired signal.
P	00000021	0	Threshold	0	0.0	100.0	1.0	20.0			Controls the maximum level of the output signal. FREQ Acoustic
P	00000021	1	Ratio	0	0.0	100.0	1.0	20.0			Controls the noise gate intensity
P	00000021	2	Attack	0	1.0	500.0	1.0	20.0			Controls how soon the gate starts to process the signal
P	00000021	3	Release	0	10.0	10000.0	1.0	200.0			Controls the noise fade-out duration time after the level drops below the threshold
P	00000021	4	Hold	0	0.0	1000.0	1.0	500.0			Controls the duration between the level dropping below the threshold and the start of the noise fade-out.
P	00000021	6	Side Chain	0	0.0	10.0	1.0	0.0			Selects side chain key input source; please set this parameter carefully to match the actual input you're using, or the
E	00000023	Limiter	DYN	Limiter	
P	00000023	0	Threshold	0	-6.0	0.0	0.1	-3.0			
E	01000000	Acoustic Refiner	FREQ	Acoustic	
P	01000000	0	Shape	0	0.0	100.0	1.0	50.0			Controls the detailed effect character
E	01000001	AC Sim	FREQ	Acoustic	This is an acoustic simulator designed for electric guitars that provides an adjustable range wide enough to give an ordinary electric guitar a variety of natural and realistic acoustic tones.
P	01000001	0	Body	0	0.0	100.0	1.0	50.0			Controls the "body resonance" (low frequency response)
P	01000001	1	Top	0	0.0	100.0	1.0	50.0			Controls the upper harmonics (high frequency response)
P	01000001	2	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output level
P	01000001	3	Mode	2	0.0	3.0	1.0	2.0	Standard|Jumbo|Enhanced|Piezo		Selects from 4 different sound
E	01000003	Low Pass	FREQ	Filter	This is a low pass filter that lets the lows go and attenuates the highs.
P	01000003	0	Gain	0	-12.0	12.0	1.0	-6.0		dB	Controls the filter gain by ±12dB
P	01000003	1	Freq	0	20.0	20000.0	1.0	6000.0		Hz	Controls the filter center frequency
P	01000003	2	Q	0	0.1	10.0	0.01	0.71			Controls the filter Q
P	01000003	3	Level	0	0.0	100.0	1.0	50.0			Controls the effect output
E	01000004	Band Pass	FREQ	Filter	This is a band pass filter that lets a selected frequency range go and attenuates others.
P	01000004	0	Gain	0	-12.0	12.0	1.0	-6.0		dB	Controls the filter gain by ±12dB
P	01000004	1	Freq	0	20.0	20000.0	1.0	1000.0		Hz	Controls the filter center frequency
P	01000004	2	Q	0	0.1	10.0	0.01	0.71			Controls the filter Q
P	01000004	3	Level	0	0.0	100.0	1.0	50.0			Controls the effect output
E	01000005	High Pass	FREQ	Filter	This is a high pass filter that lets the highs go and attenuates lows.
P	01000005	0	Gain	0	-12.0	12.0	1.0	-6.0		dB	Controls the filter gain by ±12dB
P	01000005	1	Freq	0	20.0	20000.0	1.0	400.0		Hz	Controls the filter center frequency
P	01000005	2	Q	0	0.1	10.0	0.01	0.71			Controls the filter Q
P	01000005	3	Level	0	0.0	100.0	1.0	50.0			Controls the effect output
E	01000006	Notch	FREQ	Filter	This is a notch filter that boosts/cuts selected frequency range. The filter shape is very narrow so you can use it to accurately eliminate unwanted feedback or fine tune your tone.
P	01000006	0	Gain	0	-12.0	12.0	1.0	-6.0		dB	Controls the filter gain by ±12dB
P	01000006	1	Freq	0	20.0	20000.0	1.0	200.0		Hz	Controls the filter center frequency
P	01000006	2	Q	0	0.1	10.0	0.01	3.0			Controls the filter Q
P	01000006	3	Level	0	0.0	100.0	1.0	50.0			Controls the effect output
E	01000007	Peak	FREQ	Filter	This is a peak filter that boosts/cuts a certain frequency range. Like a frequency band on a parametric EQ, this model is great tool for tone shaping.
P	01000007	0	Gain	0	-12.0	12.0	1.0	3.0		dB	Controls the filter gain by ±12dB
P	01000007	1	Freq	0	20.0	20000.0	1.0	1000.0		Hz	Controls the filter center frequency
P	01000007	2	Q	0	0.1	10.0	0.01	0.71			Controls the filter Q
P	01000007	3	Level	0	0.0	100.0	1.0	50.0			Controls the effect output
E	01000008	Low Shelf	FREQ	Filter	This is a low shelf filter that boosts/cuts signal below a set frequency which is great for effectively boosting/eliminating low ends.
P	01000008	0	Gain	0	-12.0	12.0	1.0	-3.0		dB	Controls the filter gain by ±12dB
P	01000008	1	Freq	0	20.0	20000.0	1.0	100.0		Hz	Controls the filter center frequency
P	01000008	2	Q	0	0.1	10.0	0.01	0.71			Controls the filter Q
P	01000008	3	Level	0	0.0	100.0	1.0	50.0			Controls the effect output
E	01000009	High Shelf	FREQ	Filter	This is a high shelf filter that boosts/cuts signal above a set frequency which is great for effectively boosting/eliminating low ends.
P	01000009	0	Gain	0	-12.0	12.0	1.0	-3.0		dB	Controls the filter gain by ±12dB
P	01000009	1	Freq	0	20.0	20000.0	1.0	10000.0		Hz	Controls the filter center frequency
P	01000009	2	Q	0	0.1	10.0	0.01	0.71			Controls the filter Q
P	01000009	3	Level	0	0.0	100.0	1.0	50.0			Controls the effect output
E	0100000A	Tilt EQ	FREQ	Filter	This is a tilt filter, a quick tool for tone sculpting. Like a seesaw, it boosts the signal above a set frequency and cuts the signal below it, or vice versa.
P	0100000A	0	Gain	0	-12.0	12.0	1.0	3.0		dB	Controls the filter gain by ±12dB
P	0100000A	1	Freq	0	20.0	20000.0	1.0	1000.0		Hz	Controls the filter center frequency
P	0100000A	2	Q	0	0.1	10.0	0.01	0.71			Controls the filter Q
P	0100000A	3	Level	0	0.0	100.0	1.0	50.0			Controls the effect output
E	0100000B	Moo VCF LP	FREQ	Filter	This is a low pass filter that lets the lows go and attenuates the highs. Inspired by the legendary Moog® VCF, it gives you a lot of fun to use with synths, and it's also great on guitar/bass to create something synth-y.
P	0100000B	0	Cutoff	0	20.0	20000.0	1.0	5000.0		Hz	Controls the cutoff frequency
P	0100000B	1	Reso	0	0.0	100.0	1.0	50.0			Controls the filter resonance
P	0100000B	2	Level	0	0.0	100.0	1.0	50.0			Controls the effect output
E	0100000C	Moo VCF BP	FREQ	Filter	This is a band pass filter that lets a selected frequency range go and attenuates others. Inspired by the legendary Moog® VCF, it gives you a lot of fun to use with synths, and it's also great on guitar/bass to create something synth-y.
P	0100000C	0	Freq	0	20.0	20000.0	1.0	1000.0		Hz	Controls the filter center frequency
P	0100000C	1	Reso	0	0.0	100.0	1.0	50.0			Controls the filter resonance
P	0100000C	2	Level	0	0.0	100.0	1.0	50.0			Controls the effect output
E	0100000D	Moo VCF HP	FREQ	Filter	This is a high pass filter that lets the highs go and attenuates the lows. Inspired by the legendary Moog® VCF, it gives you a lot of fun to use with synths, and it's also great on guitar/bass to create something synth-y.
P	0100000D	0	Cutoff	0	20.0	20000.0	1.0	1000.0		Hz	Controls the cutoff frequency
P	0100000D	1	Reso	0	0.0	100.0	1.0	50.0			Controls the filter resonance
P	0100000D	2	Level	0	0.0	100.0	1.0	50.0			Controls the effect output Envelope Filter
E	01000010	Toucher G	FREQ	Envelope Filter	Toucher G is an envelope filter designed for guitars, offering you a wide range of tonal variety. Set the Sense, Range, and Q parameters to fit your instrument and playing style.
P	01000010	0	Sense	0	0.0	100.0	1.0	50.0			Controls the effect sensitivity
P	01000010	1	Range	0	0.0	100.0	1.0	50.0			Controls the filter frequency range
P	01000010	2	Q	0	0.0	100.0	1.0	50.0			Controls the filter sharpness
P	01000010	3	Level	0	0.0	100.0	1.0	50.0			Controls the output level
E	01000011	Toucher B	FREQ	Envelope Filter	Toucher B is an envelope filter designed for basses, offering you a wide range of tonal variety. Set the Sense, Range, and Q parameters to fit your instrument and playing style.
P	01000011	0	Sense	0	0.0	100.0	1.0	50.0			Controls the effect sensitivity
P	01000011	1	Range	0	0.0	100.0	1.0	50.0			Controls the filter frequency range
P	01000011	2	Q	0	0.0	100.0	1.0	50.0			Controls the filter sharpness
P	01000011	3	Level	0	0.0	100.0	1.0	50.0			Controls the output level
E	01000012	Moo VCF Env	FREQ	Envelope Filter	This is an envelope filter inspired by the legendary Moog® VCF. This is a lot of fun to use with synths, and it's also great on guitar/bass to create something synth-y.
P	01000012	0	Sense	0	0.0	100.0	1.0	50.0			Controls the sensitivity
P	01000012	1	Mode	2	0.0	2.0	1.0	0.0	LP|BP|HP		Controls the filter mode
P	01000012	2	Freq	0	0.0	100.0	1.0	50.0			Controls the filter center frequency
P	01000012	3	Q	0	0.0	100.0	1.0	50.0			Controls the filter Q
P	01000012	4	Dry Level	0	0.0	100.0	1.0	50.0			Controls the dry signal amount
P	01000012	5	Level	0	0.0	100.0	1.0	50.0			Controls the effect output
E	01000013	Envelope	FREQ	Envelope Filter	This is a highly customable envelope filter. Fine tune the knobs onboard to
P	01000013	0	Sweep	2	0.0	1.0	1.0	0.0	Up|Down		Selects filter sweeping direction
P	01000013	1	Sense	0	0.0	100.0	1.0	50.0			Controls the sensitivity
P	01000013	2	Spread	0	0.0	100.0	1.0	50.0			Controls the filter stereo separation
P	01000013	3	Mode	2	0.0	2.0	1.0	0.0	LP|BP|HP		Controls the filter mode
P	01000013	4	Range	0	0.0	100.0	1.0	50.0			Controls the filter frequency range
P	01000013	5	Freq	0	0.0	100.0	1.0	50.0			Controls the filter frequency range midpoint
P	01000013	6	Q	0	0.0	100.0	1.0	50.0			Controls the filter Q
P	01000013	7	Dry Level	0	0.0	100.0	1.0	50.0			Controls the dry signal amount
P	01000013	8	Level	0	0.0	100.0	1.0	50.0			Controls the effect output Auto Filter
E	01000014	Vocal Filter	FREQ	Auto Filter	Fine tune the knobs onboard to make your creations.You can use Tap Tempo function to control the effect speed by turning on the Sync switch. When the Sync switch is on, turn the Rate knob to set a proper tap divide value. The default value is 1/4 (no division).
P	01000014	0	Wave Shape	0	0.0	4.0	1.0	0.0			Selects the LFO modulation waveform applied to the filter
P	01000014	1	Phase	0	0.0	4.0	1.0	0.0			Controls the LFO modulation L/R phase offset
P	01000014	2	Rate	0	0.1	10.0	0.01	0.5		Hz	Controls the LFO speed (effect speed)
P	01000014	3	Vowel 1	0	0.0	4.0	1.0	0.0			
P	01000014	4	Vowel 2	0	0.0	4.0	1.0	1.0			
P	01000014	5	Depth	0	0.0	100.0	1.0	50.0			Controls the effect depth
P	01000014	6	Level	0	0.0	100.0	1.0	50.0			Controls the effect output
P	01000014	7	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
E	01000016	Crier G	FREQ	Auto Filter	The Crier G is a controllable band pass filter which delivers a variety of auto- wah effects. Designed for guitars, this model has many parameters for shaping the tone of your wah sound. Start with the frequency range adjustment to decide the basic flavor of your wah- wah. You can use Tap Tempo function to control the effect speed by turning on the Sync switch. When the Sync switch is on, turn the Rate knob to set a proper tap divide value. The default value is 1/4 (no division).
P	01000016	0	Wave Shape	0	0.0	4.0	1.0	0.0			Selects the LFO modulation waveform applied to the filter
P	01000016	1	Rate	0	0.1	10.0	0.01	0.5		Hz	Controls the effect speed
P	01000016	2	Range	0	0.0	100.0	1.0	50.0			Controls the filter frequency range
P	01000016	3	Q	0	0.0	100.0	1.0	50.0			Controls the sharpness of the filter
P	01000016	4	Level	0	0.0	100.0	1.0	50.0			Controls the output level
P	01000016	5	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
E	01000017	Crier B	FREQ	Auto Filter	The Crier B is a controllable band pass filter which delivers a variety of auto- wah effects. Designed for basses, this model has many parameters for shaping the tone of your wah sound. Start with the frequency range adjustment to decide the basic flavor of your wah- wah. You can use Tap Tempo function to control the effect speed by turning on the Sync switch. When the Sync switch is on, turn the Rate knob to set a proper tap divide value. The default value is 1/4 (no division).
P	01000017	0	Wave Shape	0	0.0	4.0	1.0	0.0			Selects the LFO modulation waveform applied to the filter
P	01000017	1	Rate	0	0.1	10.0	0.01	0.5		Hz	Controls the effect speed
P	01000017	2	Range	0	0.0	100.0	1.0	50.0			Controls the filter frequency range
P	01000017	3	Q	0	0.0	100.0	1.0	50.0			Controls the sharpness of the filter
P	01000017	4	Level	0	0.0	100.0	1.0	50.0			Controls the output level
P	01000017	5	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
E	01000018	LFO Filter	FREQ	Auto Filter	You can use Tap Tempo function to control the effect speed by turning on the Sync switch. When the Sync switch is on, turn the Rate knob to set a proper tap divide value. The default value is 1/4 (no division).
P	01000018	0	Wave Shape	0	0.0	4.0	1.0	0.0			Selects the LFO modulation waveform applied to the filter
P	01000018	1	Phase	0	0.0	4.0	1.0	0.0			Controls the LFO modulation L/R phase offset
P	01000018	2	Rate	0	0.1	10.0	0.01	0.5		Hz	Controls the LFO speed (effect speed)
P	01000018	3	Mode	2	0.0	2.0	1.0	0.0	LP|BP|HP		Controls the filter mode
P	01000018	4	Range	0	0.0	100.0	1.0	50.0			Controls the filter frequency range
P	01000018	5	Freq	0	0.0	100.0	1.0	50.0			Controls the filter frequency range midpoint
P	01000018	6	Q	0	0.0	100.0	1.0	50.0			Controls the filter Q
P	01000018	7	Dry Level	0	0.0	100.0	1.0	50.0			Controls the dry signal amount
P	01000018	8	Level	0	0.0	100.0	1.0	50.0			Controls the effect output
P	01000018	9	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
E	0100001A	Path Filter 8	FREQ	Auto Filter	This model is a 8-step filter machine for creating synth-like sounds. Each step features an individual frequency control, and a rate control sets the sequencing speed. You can use Tap Tempo function to control the effect speed by turning on the Sync switch. When the Sync switch is on, turn the Rate knob to set a proper tap divide value. The default value is 1/4 (no division).
P	0100001A	0	Step 1	0	0.0	100.0	1.0	10.0			
P	0100001A	1	Step 2	0	0.0	100.0	1.0	30.0			
P	0100001A	2	Step 3	0	0.0	100.0	1.0	55.0			
P	0100001A	3	Step 4	0	0.0	100.0	1.0	85.0			
P	0100001A	4	Step 5	0	0.0	100.0	1.0	100.0			
P	0100001A	5	Step 6	0	0.0	100.0	1.0	85.0			
P	0100001A	6	Step 7	0	0.0	100.0	1.0	55.0			
P	0100001A	7	Step 8	0	0.0	100.0	1.0	30.0			
P	0100001A	8	Rate	0	0.1	20.0	0.01	4.0		Hz	Controls the sequencing speed
P	0100001A	9	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
E	0100001B	Pattern Filter	FREQ	Auto Filter	This model is a pattern filter machine for creating synth-like sounds. It provides max. 8 steps and 8 different patterns. A rate control sets the sequencing speed. You can use Tap Tempo function to control the effect speed by turning on the Sync switch. When the Sync switch is on, turn the Rate knob to set a proper tap divide value. The default value is 1/4 (no division).
P	0100001B	0	Step	0	1.0	8.0	1.0	8.0			Selects the numbers of steps
P	0100001B	1	Pattern	0	1.0	8.0	1.0	1.0			
P	0100001B	2	Rate	0	0.1	20.0	0.01	4.0		Hz	Controls the sequencing speed
P	0100001B	3	Shape	0	0.0	100.0	1.0	50.0			Controls the filter width
P	0100001B	4	Reso	0	0.0	100.0	1.0	50.0			Controls the filter resonance
P	0100001B	5	Level	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0100001B	6	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off Pitch Analog Octa (Mono I/O) This model is a monophonic octaver that creates notes one octave lower and two octaves lower. Single note processing and individual wet/dry signal control recreate the vintage "dirty" analog octave pedal sounds.
E	01000025	Analog Octa 1	FREQ	Pitch	
P	01000025	0	Oct 1	0	0.0	100.0	1.0	50.0			
P	01000025	1	Oct 2	0	0.0	100.0	1.0	50.0			
P	01000025	2	Dry	0	0.0	100.0	1.0	50.0			
E	01000026	Dual Pitch	FREQ	Pitch	2 octaves pitch shifting range. Detailed pitch shifting settings can bring you lots of fun.
P	01000026	0	Pitch 1	0	-24.0	24.0	1.0	12.0			
P	01000026	1	Detune 1	0	-50.0	50.0	1.0	-20.0			
P	01000026	2	Delay 1	0	0.0	100.0	1.0	0.0			
P	01000026	3	Pan 1	0	-100.0	100.0	1.0	10.0			
P	01000026	4	Level 1	0	0.0	100.0	1.0	50.0			
P	01000026	5	Pitch 2	0	-24.0	24.0	1.0	-12.0			
P	01000026	6	Detune 2	0	-50.0	50.0	1.0	0.0			
P	01000026	7	Delay 2	0	0.0	100.0	1.0	0.0			
P	01000026	8	Pan 2	0	-100.0	100.0	1.0	-10.0			
P	01000026	9	Level 2	0	0.0	100.0	1.0	50.0			
P	01000026	10	Tone	0	0.0	100.0	1.0	50.0			Controls the effect tone
P	01000026	11	Mix	0	0.0	100.0	1.0	50.0			Controls the overall dry/wet signal ratio
P	01000026	12	Output	0	0.0	100.0	1.0	50.0			Controls the overall output
E	01000027	Pitch Shift	FREQ	Pitch	This model is a polyphonic pitch shifter with max. 2 octaves pitch shifting range. Individual mix/max pitch range settings can bring you lots of fun. Assign the Position parameter to your expression pedal, turn the expression pedal on, and you can bend the pitch by moving the pedal back and forth.
P	01000027	0	Min Pitch	0	-24.0	24.0	1.0	0.0			
P	01000027	1	Max Pitch	0	-24.0	24.0	1.0	12.0			
P	01000027	2	Position	0	0.0	100.0	1.0	0.0			Controls the pedal position (min=0, max=100)
P	01000027	3	Tone	0	0.0	100.0	1.0	50.0			Controls the effect tone
P	01000027	4	Level	0	0.0	100.0	1.0	50.0			Controls the effect output
E	01000029	Detune	FREQ	Pitch	Use the Dry, Wet and Detune knobs to expand your sonic dimensions.
P	01000029	0	Detune	0	-50.0	50.0	1.0	-25.0			Controls the detune amount by ±50 cents
P	01000029	1	Wet	0	0.0	100.0	1.0	100.0			
P	01000029	2	Dry	0	0.0	100.0	1.0	100.0			
E	0100002A	Dual Detune	FREQ	Pitch	
P	0100002A	0	Detune 1	0	-50.0	50.0	1.0	-20.0			
P	0100002A	1	Delay 1	0	0.0	100.0	1.0	0.0			
P	0100002A	2	Pan 1	0	-100.0	100.0	1.0	-100.0			
P	0100002A	3	Level 1	0	0.0	100.0	1.0	50.0			
P	0100002A	4	Detune 2	0	-50.0	50.0	1.0	20.0			
P	0100002A	5	Delay 2	0	0.0	100.0	1.0	0.0			
P	0100002A	6	Pan 2	0	-100.0	100.0	1.0	100.0			
P	0100002A	7	Level 2	0	0.0	100.0	1.0	50.0			
P	0100002A	8	Tone	0	0.0	100.0	1.0	50.0			Controls the effect tone
P	0100002A	9	Mix	0	0.0	100.0	1.0	50.0			Controls the overall dry/wet signal ratio
P	0100002A	10	Output	0	0.0	100.0	1.0	50.0			Controls the overall output
E	0100002B	String Shifter	FREQ	Pitch	This model is a polyphonic pitch shifter. You can use it as a virtual capo, or use it to simulate down tunings on your guitar.
P	0100002B	0	Shift	0	-12.0	12.0	1.0	-1.0			Controls the pitch shifting range by ±12 semitones
P	0100002B	1	Detune	0	-50.0	50.0	1.0	0.0			Fine tunes the pitch correction by ±50 cents
P	0100002B	2	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
E	0100002D	12-Stringer	FREQ	Special	
P	0100002D	0	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
E	0100002E	Bit Krusher	FREQ	Special	This model is a sweet-sounding bitcrusher/sample rate reducer with full control over the bit resolution and sample rate. Use the low pass filter and high pass filter onboard to get your own sound variations.
P	0100002E	0	Mix	0	0.0	100.0	1.0	50.0			Controls the wet/dry signal ratio of the effect
P	0100002E	1	Krush	0	0.0	100.0	1.0	20.0			Controls the sample rate of the effect
P	0100002E	2	Bit	0	0.0	100.0	1.0	20.0			Controls the bit resolution of the effect
P	0100002E	3	Hi Cut	0	0.0	100.0	1.0	50.0			Controls the cutoff frequency of the high cut filter
P	0100002E	4	Lo Cut	0	0.0	100.0	1.0	50.0			Controls the cutoff frequency of the low cut filter
E	0100002F	Ring Mod	FREQ	Special	This is a ring modulator which produces interesting inharmonic frequency spectra. The Freq, Tone and Mix controls are tweak up unique bell and chime effects, and a Fine knob gives you extra control over the frequency.
P	0100002F	0	Mix	0	0.0	100.0	1.0	50.0			Controls the wet/dry signal ratio
P	0100002F	1	Freq	0	0.0	100.0	1.0	50.0			Controls the overall modulation frequency
P	0100002F	2	Fine	0	-50.0	50.0	1.0	0.0			Fine tune the modulation frequency by +/- 50Hz
P	0100002F	3	Tone	0	0.0	100.0	1.0	50.0			Controls the effect tone
E	01000032	Telephone Line	FREQ	Special	This special filter makes you sound like you're playing over an old phone. Tweak the Noise and Shake knobs to get a seriously iffy connection.
P	01000032	0	Noise	0	0.0	100.0	1.0	30.0			Controls the background noise amount
P	01000032	1	Shake	0	0.0	100.0	1.0	30.0			Controls the sound vibration
E	01000033	Satisfaction	FREQ	Special	Can't get no satisfaction! This model is a tape saturation simulator that simulates the sound character of a vintage reel- to-reel tape recorder, bringing you unbeatable analog warmth and natural distortion.
P	01000033	0	Saturation	0	0.0	100.0	1.0	50.0			Controls the effect gain
P	01000033	1	Mix	0	0.0	100.0	1.0	50.0			Controls the effect wet/dry signal ratio
P	01000033	2	Output	0	0.0	100.0	1.0	50.0			Controls the effect output volume
P	01000033	3	High Cut	0	0.0	100.0	1.0	50.0			Cuts the effect high frequency signal
E	01000034	Mic Lab	FREQ	Special	This filter is a vintage microphone simulator that makes you sound like you're rocking through a pre-war microphone. Use the Mic Type knob to pick the sound you like best.
P	01000034	0	Mic Type	2	0.0	2.0	1.0	0.0	1930s Carbon|1930s Dynamic|1940s Dynamic		Selects from three different sound characters
P	01000034	1	Gain	0	0.0	100.0	1.0	50.0			Controls the output level WAH
E	01000035	Guitar EQ 1	EQ	EQ	This is an equalizer made for guitar. You can use this 5-band EQ to control your sound, eliminate unwanted feedback, and expand your tone.
P	01000035	0	125Hz	4	-50.0	50.0	1.0	0.0			
P	01000035	1	400Hz	4	-50.0	50.0	1.0	0.0			
P	01000035	2	800Hz	4	-50.0	50.0	1.0	0.0			
P	01000035	3	1.6kHz	4	-50.0	50.0	1.0	0.0			
P	01000035	4	4kHz	4	-50.0	50.0	1.0	0.0			
P	01000035	5	Volume	4	0.0	100.0	1.0	50.0			Controls the output level
E	01000036	Guitar EQ 2	EQ	EQ	This is an equalizer made for guitar. You can use this 5-band EQ to control your sound, eliminate unwanted feedback, and expand your tone.
P	01000036	0	100Hz	4	-50.0	50.0	1.0	0.0			
P	01000036	1	500Hz	4	-50.0	50.0	1.0	0.0			
P	01000036	2	1kHz	4	-50.0	50.0	1.0	0.0			
P	01000036	3	3kHz	4	-50.0	50.0	1.0	0.0			
P	01000036	4	6kHz	4	-50.0	50.0	1.0	0.0			
P	01000036	5	Volume	4	0.0	100.0	1.0	50.0			Controls the output level
E	01000039	Bass EQ 1	EQ	EQ	This is an equalizer made for bass. You can use this 5-band EQ to control your sound, eliminate unwanted feedback, and expand your tone.
P	01000039	0	33Hz	4	-50.0	50.0	1.0	0.0			
P	01000039	1	150Hz	4	-50.0	50.0	1.0	0.0			
P	01000039	2	600Hz	4	-50.0	50.0	1.0	0.0			
P	01000039	3	2kHz	4	-50.0	50.0	1.0	0.0			
P	01000039	4	8kHz	4	-50.0	50.0	1.0	0.0			
P	01000039	5	Volume	4	0.0	100.0	1.0	50.0			Controls the output level
E	0100003A	Bass EQ 2	EQ	EQ	This is an equalizer made for bass. You can use this 5-band EQ to control your sound, eliminate unwanted feedback, and expand your tone.
P	0100003A	0	50Hz	4	-50.0	50.0	1.0	0.0			
P	0100003A	1	120Hz	4	-50.0	50.0	1.0	0.0			
P	0100003A	2	400Hz	4	-50.0	50.0	1.0	0.0			
P	0100003A	3	800Hz	4	-50.0	50.0	1.0	0.0			
P	0100003A	4	4.5kHz	4	-50.0	50.0	1.0	0.0			
P	0100003A	5	Volume	4	0.0	100.0	1.0	50.0			Controls the output level
E	0100003C	V-EQ	EQ	EQ	Our V-EQ is an equalizer based on the legendary Mesa/Boogie®* 5-band graphic EQ module found on Mesa/ Boogie® Mark™* Series amps. Put this classic EQ right before your amp or distortion and hear the magic.
P	0100003C	0	80Hz	4	-50.0	50.0	1.0	0.0			
P	0100003C	1	240Hz	4	-50.0	50.0	1.0	0.0			
P	0100003C	2	750Hz	4	-50.0	50.0	1.0	0.0			
P	0100003C	3	2.2kHz	4	-50.0	50.0	1.0	0.0			
P	0100003C	4	6.6kHz	4	-50.0	50.0	1.0	0.0			
E	0100003D	Graphic 7	EQ	EQ	This is a 7-band equalizer based on a widely used white guitar EQ pedal with max. ±15dB boost/cut range. You can use this EQ to control your sound, eliminate unwanted feedback, and expand your tone.
P	0100003D	0	100Hz	4	-50.0	50.0	1.0	0.0			
P	0100003D	1	200Hz	4	-50.0	50.0	1.0	0.0			
P	0100003D	2	400Hz	4	-50.0	50.0	1.0	0.0			
P	0100003D	3	800Hz	4	-50.0	50.0	1.0	0.0			
P	0100003D	4	1.6kHz	4	-50.0	50.0	1.0	0.0			
P	0100003D	5	3.2kHz	4	-50.0	50.0	1.0	0.0			
P	0100003D	6	6.4kHz	4	-50.0	50.0	1.0	0.0			
P	0100003D	7	Level	4	0.0	100.0	1.0	50.0			Controls the output level by ±15dB
E	0100003F	Graphic 7B	EQ	EQ	This is a 7-band bass equalizer based on a widely used white bass EQ pedal with max. ±15dB boost/cut range. You can use this EQ to control your sound, eliminate unwanted feedback, and expand your tone.
P	0100003F	0	50Hz	4	-50.0	50.0	1.0	0.0			
P	0100003F	1	120Hz	4	-50.0	50.0	1.0	0.0			
P	0100003F	2	400Hz	4	-50.0	50.0	1.0	0.0			
P	0100003F	3	500Hz	4	-50.0	50.0	1.0	0.0			
P	0100003F	4	800Hz	4	-50.0	50.0	1.0	0.0			
P	0100003F	5	4.5kHz	4	-50.0	50.0	1.0	0.0			
P	0100003F	6	10kHz	4	-50.0	50.0	1.0	0.0			
P	0100003F	7	Level	4	0.0	100.0	1.0	50.0			Controls the output level by ±15dB
E	01000043	Graphic EQ	EQ	EQ	This is a 10-band equalizer suitable for any instrument.
P	01000043	0	31Hz	0	-12.0	12.0	1.0	0.0		dB	
P	01000043	1	63Hz	0	-12.0	12.0	1.0	0.0		dB	
P	01000043	2	125Hz	0	-12.0	12.0	1.0	0.0		dB	
P	01000043	3	250Hz	0	-12.0	12.0	1.0	0.0		dB	
P	01000043	4	500Hz	0	-12.0	12.0	1.0	0.0		dB	
P	01000043	5	1kHz	0	-12.0	12.0	1.0	0.0		dB	
P	01000043	6	2kHz	0	-12.0	12.0	1.0	0.0		dB	
P	01000043	7	4kHz	0	-12.0	12.0	1.0	0.0		dB	
P	01000043	8	8kHz	0	-12.0	12.0	1.0	0.0		dB	
P	01000043	9	16kHz	0	-12.0	12.0	1.0	0.0		dB	
P	01000043	10	Level	0	0.0	100.0	1.0	50.0			Controls the output level MOD Chorus
E	01000044	80s Detune	FREQ	Pitch	This is a detune effect simulates the detune effect coming from THAT legendary 1980s red pitch bend pedal. Great for producing 1980s tone.
P	01000044	0	Mode	2	0.0	1.0	1.0	0.0	Shallow|Deep		Selects from two detuning modes
E	01000045	Quad Detune	FREQ	Pitch	
P	01000045	0	Detune 1	0	-50.0	50.0	1.0	-20.0			
P	01000045	1	Delay 1	0	0.0	100.0	1.0	0.0			
P	01000045	2	Pan 1	0	-100.0	100.0	1.0	-100.0			
P	01000045	3	Level 1	0	0.0	100.0	1.0	50.0			
P	01000045	4	Detune 2	0	-50.0	50.0	1.0	20.0			
P	01000045	5	Delay 2	0	0.0	100.0	1.0	0.0			
P	01000045	6	Pan 2	0	-100.0	100.0	1.0	100.0			
P	01000045	7	Level 2	0	0.0	100.0	1.0	50.0			
P	01000045	8	Detune 3	0	-50.0	50.0	1.0	-40.0			
P	01000045	9	Delay 3	0	0.0	100.0	1.0	0.0			
P	01000045	10	Pan 3	0	-100.0	100.0	1.0	-50.0			
P	01000045	11	Level 3	0	0.0	100.0	1.0	50.0			
P	01000045	12	Detune 4	0	-50.0	50.0	1.0	40.0			
P	01000045	13	Delay 4	0	0.0	100.0	1.0	0.0			
P	01000045	14	Pan 4	0	-100.0	100.0	1.0	50.0			
P	01000045	15	Level 4	0	0.0	100.0	1.0	50.0			
P	01000045	16	Tone	0	0.0	100.0	1.0	50.0			Controls the effect tone
P	01000045	17	Mix	0	0.0	100.0	1.0	50.0			Controls the overall dry/wet signal ratio
P	01000045	18	Output	0	0.0	100.0	1.0	50.0			Controls the overall output
E	01000046	Digital Octa	FREQ	Pitch	Individual octave voice control and dry signal control can bring you lots of fun, and polyphonic processing support means playing chords is absolutely no problem.
P	01000046	0	Hi Level	0	0.0	100.0	1.0	50.0			Controls the volume of higher octave (1 oct up)
P	01000046	1	Hi Pan	0	-100.0	100.0	1.0	0.0			
P	01000046	2	Lo Level	0	0.0	100.0	1.0	50.0			
P	01000046	3	Lo Pan	0	-100.0	100.0	1.0	0.0			
P	01000046	4	Tone	0	0.0	100.0	1.0	50.0			Controls the effect tone
P	01000046	5	Mix	0	0.0	100.0	1.0	50.0			Controls the wet/dry signal ratio
P	01000046	6	Output	0	0.0	100.0	1.0	50.0			Controls the overall output
E	01000047	Analog Octa 2	FREQ	Pitch	
P	01000047	0	Oct 1	0	0.0	100.0	1.0	50.0			
P	01000047	1	Oct 2	0	0.0	100.0	1.0	50.0			
P	01000047	2	Dry	0	0.0	100.0	1.0	50.0			
E	01000048	Quad Pitch	FREQ	Pitch	Detailed pitch shifting settings can bring you lots of fun.
P	01000048	0	Pitch 1	0	-24.0	24.0	1.0	12.0			
P	01000048	1	Detune 1	0	-50.0	50.0	1.0	-20.0			
P	01000048	2	Delay 1	0	0.0	100.0	1.0	0.0			
P	01000048	3	Pan 1	0	-100.0	100.0	1.0	0.0			
P	01000048	4	Level 1	0	0.0	100.0	1.0	50.0			
P	01000048	5	Pitch 2	0	-24.0	24.0	1.0	-12.0			
P	01000048	6	Detune 2	0	-50.0	50.0	1.0	0.0			
P	01000048	7	Delay 2	0	0.0	100.0	1.0	0.0			
P	01000048	8	Pan 2	0	-100.0	100.0	1.0	0.0			
P	01000048	9	Level 2	0	0.0	100.0	1.0	50.0			
P	01000048	10	Pitch 3	0	-24.0	24.0	1.0	24.0			
P	01000048	11	Detune 3	0	-50.0	50.0	1.0	-20.0			
P	01000048	12	Delay 3	0	0.0	100.0	1.0	0.0			
P	01000048	13	Pan 3	0	-100.0	100.0	1.0	50.0			
P	01000048	14	Level 3	0	0.0	100.0	1.0	25.0			
P	01000048	15	Pitch 4	0	-24.0	24.0	1.0	-24.0			
P	01000048	16	Detune 4	0	-50.0	50.0	1.0	0.0			
P	01000048	17	Delay 4	0	0.0	100.0	1.0	0.0			
P	01000048	18	Pan 4	0	-100.0	100.0	1.0	-50.0			
P	01000048	19	Level 4	0	0.0	100.0	1.0	25.0			
P	01000048	20	Tone	0	0.0	100.0	1.0	50.0			Controls the effect tone
P	01000048	21	Mix	0	0.0	100.0	1.0	50.0			Controls the overall dry/wet signal ratio
P	01000048	22	Output	0	0.0	100.0	1.0	50.0			Controls the overall output
E	0100004B	Global EQ 2	Global EQ	EQ	
P	0100004B	0	LO CUT ON/OFF	0	0.0	1.0	1.0	0.0			
P	0100004B	1	LO CUT FREQ	0	20.0	20000.0	1.0	20.0		Hz	
P	0100004B	2	LO CUT Q	0	0.1	10.0	0.01	0.71			
P	0100004B	3	LO SHELF ON/OFF	0	0.0	1.0	1.0	0.0			
P	0100004B	4	LO SHELF FREQ	0	20.0	20000.0	1.0	20.0		Hz	
P	0100004B	5	LO SHELF Q	0	0.1	10.0	0.01	0.71			
P	0100004B	6	LO SHELF GAIN	0	-20.0	20.0	1.0	0.0		dB	
P	0100004B	7	BAND 1 ON/OFF	0	0.0	1.0	1.0	1.0			
P	0100004B	8	BAND 1 FREQ	0	20.0	20000.0	1.0	100.0		Hz	
P	0100004B	9	BAND 1 Q	0	0.1	10.0	0.01	0.71			
P	0100004B	10	BAND 1 GAIN	0	-20.0	20.0	1.0	0.0		dB	
P	0100004B	11	BAND 2 ON/OFF	0	0.0	1.0	1.0	1.0			
P	0100004B	12	BAND 2 FREQ	0	20.0	20000.0	1.0	500.0		Hz	
P	0100004B	13	BAND 2 Q	0	0.1	10.0	0.01	0.71			
P	0100004B	14	BAND 2 GAIN	0	-20.0	20.0	1.0	0.0		dB	
P	0100004B	15	BAND 3 ON/OFF	0	0.0	1.0	1.0	1.0			
P	0100004B	16	BAND 3 FREQ	0	20.0	20000.0	1.0	1600.0		Hz	
P	0100004B	17	BAND 3 Q	0	0.1	10.0	0.01	0.71			
P	0100004B	18	BAND 3 GAIN	0	-20.0	20.0	1.0	0.0		dB	
P	0100004B	19	BAND 4 ON/OFF	0	0.0	1.0	1.0	1.0			
P	0100004B	20	BAND 4 FREQ	0	20.0	20000.0	1.0	5000.0		Hz	
P	0100004B	21	BAND 4 Q	0	0.1	10.0	0.01	0.71			
P	0100004B	22	BAND 4 GAIN	0	-20.0	20.0	1.0	0.0		dB	
P	0100004B	23	HI CUT ON/OFF	0	0.0	1.0	1.0	0.0			
P	0100004B	24	HI CUT FREQ	0	20.0	20000.0	1.0	20000.0		Hz	
P	0100004B	25	HI CUT Q	0	0.1	10.0	0.01	0.71			
P	0100004B	26	HI SHELF ON/OFF	0	0.0	1.0	1.0	0.0			
P	0100004B	27	HI SHELF FREQ	0	20.0	20000.0	1.0	20000.0		Hz	
P	0100004B	28	HI SHELF Q	0	0.1	10.0	0.01	0.71			
P	0100004B	29	HI SHELF GAIN	0	-20.0	20.0	1.0	0.0		dB	
P	0100004B	30	VOLUME	0	0.0	100.0	1.0	50.0			
E	0100004C	Para EQ 2	EQ	EQ	This is a 5-band parametric equalizer with selectable filter types that suitable for any instrument. Band 3 filter shape is fixed to Peak.
P	0100004C	0	Band 1 Type	2	0.0	2.0	1.0	0.0	Lo Cut|Lo Shelf|Peak		
P	0100004C	1	Freq 1	0	20.0	2000.0	1.0	200.0		Hz	
P	0100004C	2	Q 1	0	0.1	10.0	0.01	0.71			
P	0100004C	3	Gain 1	0	-12.0	12.0	1.0	0.0		dB	
P	0100004C	4	Band 2 Type	2	0.0	1.0	1.0	1.0	Lo Shelf|Peak		
P	0100004C	5	Freq 2	0	100.0	10000.0	1.0	1000.0		Hz	
P	0100004C	6	Q 2	0	0.1	10.0	0.01	0.71			
P	0100004C	7	Gain 2	0	-12.0	12.0	1.0	0.0		dB	
P	0100004C	8	Freq 3	0	100.0	10000.0	1.0	4000.0		Hz	
P	0100004C	9	Q 3	0	0.1	10.0	0.01	0.71			
P	0100004C	10	Gain 3	0	-12.0	12.0	1.0	0.0		dB	
P	0100004C	11	Band 4 Type	2	0.0	1.0	1.0	1.0	Hi Shelf|Peak		
P	0100004C	12	Freq 4	0	100.0	10000.0	1.0	6000.0		Hz	
P	0100004C	13	Q 4	0	0.1	10.0	0.01	0.71			
P	0100004C	14	Gain 4	0	-12.0	12.0	1.0	0.0		dB	
P	0100004C	15	Band 5 Type	2	0.0	2.0	1.0	1.0	Hi Cut|Hi Shelf|Peak		
P	0100004C	16	Freq 5	0	200.0	20000.0	1.0	10000.0		Hz	
P	0100004C	17	Q 5	0	0.1	10.0	0.01	0.71			
P	0100004C	18	Gain 5	0	-12.0	12.0	1.0	0.0		dB	
P	0100004C	19	Level	0	0.0	100.0	1.0	50.0			Controls the output level
E	0100004D	Harmony 1	FREQ	Pitch	This model is a monophonic single voice automatic harmony with max. one octave pitch shifting range. Detailed Key, Scale and Interval settings can bring you lots of fun.
P	0100004D	0	Mix	0	0.0	100.0	1.0	50.0			Controls the wet/dry signal ratio of the effect
P	0100004D	1	Key	2	0.0	11.0	1.0	0.0	C|C#|D|D#|E|F|F#|G|G#|A|A#|B		Selects the chord key according to your music
P	0100004D	2	Mode	2	0.0	7.0	1.0	0.0	Major|Minor|H. Minor|Dorian|Phrygian|Lydian|Mixolydian|Locrian		Selects the scale mode according to your music
P	0100004D	3	Interval	2	0.0	13.0	1.0	8.0	-Oct|-7th|-6th|-5th|-4th|-3rd|-2nd|+2nd|+3rd|+4th|+5th|+6th|+7th|+Oct		Selects the interval between wet and dry signal
P	0100004D	5	Smooth Mode	3	0.0	1.0	1.0	0.0	Off|On		Switch on to get a smooth note transition
E	0100004E	Harmony 2	FREQ	Pitch	This model is a monophonic dual voice automatic harmony with max. one octave pitch shifting range. Detailed Key, Scale and Interval settings can bring you lots of fun.
P	0100004E	0	Mix	0	0.0	100.0	1.0	50.0			Controls the wet/dry signal ratio of the effect
P	0100004E	1	Key	2	0.0	11.0	1.0	0.0	C|C#|D|D#|E|F|F#|G|G#|A|A#|B		Selects the chord key according to your music
P	0100004E	2	Mode	2	0.0	7.0	1.0	0.0	Major|Minor|H. Minor|Dorian|Phrygian|Lydian|Mixolydian|Locrian		Selects the scale mode according to your music
P	0100004E	3	Interval 1	2	0.0	13.0	1.0	8.0	-Oct|-7th|-6th|-5th|-4th|-3rd|-2nd|+2nd|+3rd|+4th|+5th|+6th|+7th|+Oct		
P	0100004E	4	Interval 2	2	0.0	13.0	1.0	10.0	-Oct|-7th|-6th|-5th|-4th|-3rd|-2nd|+2nd|+3rd|+4th|+5th|+6th|+7th|+Oct		
P	0100004E	6	Smooth Mode	3	0.0	1.0	1.0	0.0	Off|On		Switch on to get a smooth note transition
E	01000051	Path Filter 4	FREQ	Auto Filter	This model is a 4-step filter machine for creating synth-like sounds. Each step features an individual frequency control, and a rate control sets the sequencing speed. You can use Tap Tempo function to control the effect speed by turning on the Sync switch. When the Sync switch is on, turn the Rate knob to set a proper tap divide value. The default value is 1/4 (no division).
P	01000051	0	Step 1	0	0.0	100.0	1.0	10.0			
P	01000051	1	Step 2	0	0.0	100.0	1.0	30.0			
P	01000051	2	Step 3	0	0.0	100.0	1.0	55.0			
P	01000051	3	Step 4	0	0.0	100.0	1.0	85.0			
P	01000051	4	Rate	0	0.1	20.0	0.01	4.0		Hz	Controls the sequencing speed
P	01000051	5	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
E	01000052	Para EQ 1	EQ	EQ	This is a 4-band parametric equalizer with low/high shelving filters that suitable for any instrument.
P	01000052	0	Band 1	0	20.0	2000.0	1.0	200.0		Hz	20Hz-2000Hz Band 2, 3: 100Hz-10kHz
P	01000052	1	Q 1	0	0.1	10.0	0.01	0.71			
P	01000052	2	Gain 1	0	-12.0	12.0	1.0	0.0		dB	
P	01000052	3	Band 2	0	100.0	10000.0	1.0	1000.0		Hz	
P	01000052	4	Q 2	0	0.1	10.0	0.01	0.71			
P	01000052	5	Gain 2	0	-12.0	12.0	1.0	0.0		dB	
P	01000052	6	Band 3	0	100.0	10000.0	1.0	4000.0		Hz	
P	01000052	7	Q 3	0	0.1	10.0	0.01	0.71			
P	01000052	8	Gain 3	0	-12.0	12.0	1.0	0.0		dB	
P	01000052	9	Band 4	0	200.0	20000.0	1.0	8000.0		Hz	200Hz-20kHz Use the four bands above to control the center frequency.
P	01000052	10	Q 4	0	0.1	10.0	0.01	0.71			
P	01000052	11	Gain 4	0	-12.0	12.0	1.0	0.0		dB	
P	01000052	12	Lo Shelf	0	-12.0	12.0	1.0	0.0		dB	
P	01000052	13	Hi Shelf	0	-12.0	12.0	1.0	0.0		dB	
P	01000052	14	Level	0	0.0	100.0	1.0	50.0			Controls the output level
E	01000055	Classic PS	FREQ	Pitch	This model is a monophonic pitch shifter with max. 2 octaves pitch shifting range, simulating the classic Whammy® tone. Assign the Position parameter to your expression pedal, turn the expression pedal on, and you can bend the pitch by moving the pedal back and forth.
P	01000055	0	Range	0	0.0	5.0	1.0	2.0			Selecs the pitch shifting range
P	01000055	1	Position	0	0.0	100.0	1.0	0.0			Controls the pedal position (min=0, max=100)
P	01000055	2	Mix	0	0.0	100.0	1.0	100.0			Controls the dry/wet signal ratio
P	01000055	3	Level	0	0.0	100.0	1.0	100.0			Controls the effect output
E	01000056	Bass Line	FREQ	Pitch	This model is a polyphonic octaver that adds lower octave harmony via adjustable range parameter. Automatically complements bass line from your phrase’s root notes, just like an on-call bassist, with no impact on high- end melody.
P	01000056	0	Level	0	0.0	100.0	1.0	100.0			Controls the effect output
P	01000056	1	Range	0	0.0	100.0	1.0	50.0			Adjusts effect’s active range - lower values limit octave effect to low frequencies; higher values widen the range
E	01000057	Pitch Shift HQ	FREQ	Pitch	Hotone's next-gen effect algorithms! Leading a qualitative leap in both hearing and playing. This model is a polyphonic pitch shifter with max. 2 octaves pitch shifting range. It features more accurate intonation and better stability. Assign the Position parameter to your expression pedal, turn the expression pedal on, and you can bend the pitch by moving the pedal back and forth.
P	01000057	0	Min Pitch	0	-24.0	24.0	1.0	0.0			
P	01000057	1	Max Pitch	0	-24.0	24.0	1.0	12.0			
P	01000057	2	Position	0	0.0	100.0	1.0	0.0			Controls the pedal position (min=0, max=100)
P	01000057	3	Mix	0	0.0	100.0	1.0	50.0			Controls the wet/dry signal ratio of the effect Special
E	03000000	Green Drive	DRV	Overdrive	This model is based on the legendary Ibanez® TS-808 Tube Screamer®*. Featuring a warm, juicy overdriven sound, this Green Drive is the incomparable vintage overdrive model you've always been hoping to find.
P	03000000	0	Gain	0	0.0	100.0	1.0	40.0			Controls the overdrive amount
P	03000000	1	Tone	0	0.0	100.0	1.0	70.0			Controls the effect tone
P	03000000	2	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
E	03000001	Green 9	DRV	Overdrive	This model is based on the legendary Ibanez® TS-9 Tube Screamer®*, which was originally designed to simulate the sound of a vintage tube amplifier. Like the original, the Green 9 model has a rich, smooth and natural overdriven sound, and it won't lose any detail of your playing.
P	03000001	0	Gain	0	0.0	100.0	1.0	40.0			Controls the overdrive amount
P	03000001	1	Tone	0	0.0	100.0	1.0	70.0			Controls the effect tone
P	03000001	2	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
E	03000002	Yellow Drive	DRV	Overdrive	Based on pretty much the first overdrive pedal the world ever saw, Yellow Drive brings you the iconic beefy, cream- like overdriven sound with pronounced details and a wide dynamic response range. NO TONE CONTROL – YOU WON'T NEED IT!
P	03000002	0	Gain	0	0.0	100.0	1.0	40.0			Controls the overdrive amount
P	03000002	1	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
E	03000004	Swarm Drive	DRV	Overdrive	Based on the Providence® SOV-2 Stampede OD* pedal, this model delivers the natural overdrive tone without affecting the inherent sound character of your guitar. No matter what you need – from crunchy rhythms to singing solos, the Swarm Drive will never let you down.
P	03000004	0	Gain	0	0.0	100.0	1.0	40.0			Controls the overdrive amount
P	03000004	1	Tone	0	0.0	100.0	1.0	50.0			Controls the effect tone
P	03000004	2	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
E	03000006	Super Drive	DRV	Overdrive	This Super Drive is based on a classic, widely used overdrive which features a unique asymmetric overdrive circuitry. Delivering a rich, authentic-sounding tube-driven overdrive effect with wide tonal range, it's one of a must-have overdrive model in your effect chain.
P	03000006	0	Gain	0	0.0	100.0	1.0	50.0			Controls the overdrive amount
P	03000006	1	Tone	0	0.0	100.0	1.0	50.0			Controls the effect tone
P	03000006	2	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
E	03000008	Screamood	DRV	Overdrive	The Screamood model is a classic overdrive inspired by the evergreen TS- style overdrive served with its most enduring modification. Use the two onboard switches to find your favorite screaming mood.
P	03000008	0	Gain	0	0.0	100.0	1.0	30.0			Controls the overdrive amount
P	03000008	1	Tone	0	0.0	100.0	1.0	60.0			Controls the effect tone
P	03000008	2	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
P	03000008	3	Fat	3	0.0	1.0	1.0	0.0	Off|On		Switches extra resonance on/off
P	03000008	4	Air	3	0.0	1.0	1.0	1.0	Off|On		Switches extra presence on/off
E	03000009	Dr. Blues	DRV	Overdrive	Based on the widely used blues overdrive (and the famous PHAT-modified version), Dr. Blues is a roadmap of classic bluesy textures to take you from sweet Tennessee to screaming Texas. Turn up the GAIN knob to get a warm distortion with tons of sensitivity and a wide frequency response. It works great on bass too!
P	03000009	0	Gain	0	0.0	100.0	1.0	40.0			Controls the distortion amount
P	03000009	1	Tone	0	0.0	100.0	1.0	60.0			Controls the effect tone
P	03000009	2	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
E	0300000A	Force Drive	DRV	Overdrive	Based on the legendary Fulltone® OCD®* overdrive pedal, this model gives you that great amp-like flavor of a cranked up vintage amp. Get wild with this responsive, super powerful overdrive monster!
P	0300000A	0	Gain	0	0.0	100.0	1.0	40.0			Controls the distortion amount
P	0300000A	1	Tone	0	0.0	100.0	1.0	60.0			Controls the effect tone
P	0300000A	2	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0300000A	3	Mode	2	0.0	1.0	1.0	1.0	LP|HP		Selects from two different sound
E	0300000B	Tube Clipper	DRV	Overdrive	The Tube Clipper is based on the legendary B. K. Butler® Tube Driver®*, the REAL TUBE overdrive with a 12AX7 tube inside. Famous for the violin-like "Cliffs of Dover" tone, it sits atop many a studio pro and live musician's wish list.
P	0300000B	0	Gain	0	0.0	100.0	1.0	50.0			Controls the distortion amount
P	0300000B	1	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0300000B	2	Bass	0	0.0	100.0	1.0	50.0			
P	0300000B	3	Treble	0	0.0	100.0	1.0	50.0			
E	0300000E	Blues Butter	DRV	Overdrive	This Blues Butter overdrive model recreates the magic of the classic Bluesbreaker®* sound for you. Based on the Marshall® Bluesbreaker®* overdrive pedal, this low-mid-gain overdrive will add sweetness (and a little wildness) to your guitar sound. You can use it as a clean boost too!
P	0300000E	0	Gain	0	0.0	100.0	1.0	60.0			Controls the gain amount
P	0300000E	1	Tone	0	0.0	100.0	1.0	50.0			Controls the effect tone
P	0300000E	2	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
E	0300000F	Grand Driver	DRV	Overdrive	Based on the legendary Marshall® Drive Master* overdrive pedal, the Grand Driver model offers a 3-band tone control. It is like adding an extra amp with classic British overdrive tone to your set up. This will push your performance to an even higher level!
P	0300000F	0	Gain	0	0.0	100.0	1.0	40.0			Controls the gain amount
P	0300000F	1	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0300000F	2	Bass	0	0.0	100.0	1.0	50.0			
P	0300000F	3	Middle	0	0.0	100.0	1.0	50.0			
P	0300000F	4	Treble	0	0.0	100.0	1.0	50.0			
E	03000010	Zen Garden	DRV	Overdrive	This model is a touch-sensitive overdrive with wide-ranged dynamics. Based on the legendary Hermida® Zendrive®*, the Zen Garden delivers an overdriven tone associated with some of the finest, most costly amplifiers on the market. With the four knobs onboard, you can easily touch the soul of ZEN ！
P	03000010	0	Gain	0	0.0	100.0	1.0	40.0			Controls the overdrive amount
P	03000010	1	Tone	0	0.0	100.0	1.0	30.0			Controls the effect tone
P	03000010	2	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
P	03000010	3	Voice	0	0.0	100.0	1.0	60.0			Controls the upper harmonics character
E	03000011	Direct Touch	DRV	Overdrive	Direct Touch is based on the famous Barber® Direct Drive* overdrive pedal. Delivering sparking tube style overdrive with great clarity, you'll hear every note singing with pride and joy – just like a real vintage tube amp does!
P	03000011	0	Gain	0	0.0	100.0	1.0	40.0			Controls the distortion amount
P	03000011	1	Tone	0	0.0	100.0	1.0	50.0			Controls the effect tone
P	03000011	2	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
P	03000011	3	Harmonics	3	0.0	1.0	1.0	1.0	Off|On		Switches extra harmonics on/off
E	03000014	Faun Drive	DRV	Overdrive	Based on the legendary Klon® Centaur*, this overdrive model gives you an authentic amp-in-a-box feel with full, rich sound character that is not harsh or boomy at all. Turn Gain knob to minimum you get a superb clean boost.
P	03000014	0	Gain	0	0.0	100.0	1.0	40.0			Controls the gain amount
P	03000014	1	Tone	0	0.0	100.0	1.0	50.0			Controls the effect tone
P	03000014	2	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
E	03000016	Amore Eterno	DRV	Overdrive	This model is based on the famous Lovepedal® Eternity* overdrive pedal, a Screamer-inspired overdrive that goes beyond the green machine. Same as original, the unique Glass control makes it work great as both overdrive and clean boost. Jump in to that eternal sound beloved by Police's Andy Summers and GNR's Richard Fortus.
P	03000016	0	Gain	0	0.0	100.0	1.0	40.0			Controls the distortion amount
P	03000016	1	Tone	0	0.0	100.0	1.0	50.0			Controls the effect tone
P	03000016	2	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
E	0300001C	Precise Attack	DRV	Overdrive	Precise Attack is a modern booster/ overdrive model based on the famous Horizon Devices® Precision Drive*. Designed by Misha Mansoor, this pedal is an everything solution for progressive musicians. Plug in an extended range guitar, or run into a high gain amp to find the prog magic. Special designed Attack control tightens the low ends and makes your sound prog-y. A built-in smart noise gate reduces hum and keeps your palm muting tight.
P	0300001C	0	Gain	0	0.0	100.0	1.0	30.0			Controls the overdrive amount
P	0300001C	1	Tone	0	0.0	100.0	1.0	60.0			Controls the effect tone
P	0300001C	2	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0300001C	3	Attack	0	0.0	5.0	1.0	2.0		:1	6-mode selector; dial clockwise for a tighter, more aggressive sound
P	0300001C	4	Gate	0	0.0	100.0	1.0	10.0			Controls the built-in noise gate threshold
E	0300001E	Magic T	DRV	Overdrive	Magic T is an overdrive model based on the legendary Paul Cochrane Timmy®* overdrive (V2) pedal – one of the first transparent overdrive pedals. Like the original, Magic T pushes your amp/guitar to the limit while maintaining the original flavor and dynamics.
P	0300001E	0	Gain	0	0.0	100.0	1.0	40.0			Controls the overdrive amount
P	0300001E	1	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0300001E	2	Bass	0	0.0	100.0	1.0	50.0			
P	0300001E	3	Treble	0	0.0	100.0	1.0	50.0			
P	0300001E	4	Mode	2	0.0	2.0	1.0	1.0	I|II|III		Selects from three clipping modes: -I: asymmetrical clipping -II: symmetrical clipping -III: symmetrical clipping with more compression feel
E	03000022	Big Pie	DRV	Fuzz	Many dirt pedals released throughout the 1970s began to blur the lines between fuzz and distortion. The Big Pie is one of them. Based on the legendary Big Muff Pi®*, this model is a fresh take on the fuzz tone territory. You get a wide- ranged sound character using the TONE knob – from creamy overdrive-like sound to really aggressive fuzzy tone.
P	03000022	0	Sustain	0	0.0	100.0	1.0	40.0			Controls the gain amount
P	03000022	1	Tone	0	0.0	100.0	1.0	50.0			Controls the effect tone
P	03000022	2	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
E	03000024	Face Fuzz	DRV	Fuzz	This model is based on the legendary Dallas-Arbiter® Fuzz Face®*. Featuring a unique, unmistakable creamy sound with incredible dynamics, the pedal remains a favorite among many rock stars – Hendrix, Gilmour, Townshend and more!
P	03000024	0	Fuzz	0	0.0	100.0	1.0	50.0			Controls the gain amount
P	03000024	1	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
E	03000026	Bend Fuzz	DRV	Fuzz	This model is based on the legendary Sola Sound® Tone Bender Mk II®* fuzz pedal – the legend of the legends. We reproduced the smooth, honey-like tone that was beloved by Page and many more professional musicians.
P	03000026	0	Fuzz	0	0.0	100.0	1.0	50.0			Controls the gain amount
P	03000026	1	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
E	03000029	Plustortion	DRV	Distortion	This little yellow box has produced lots of great soundings in countless classic studio albums. Yeah, we're talking the legendary MXR® M104 Distortion +*, and this M104-based Plustortion. The Plustortion recreated the Germanium- powered soft clipping distortion, like what Randy Rhoads and other hard rockers do!
P	03000029	0	Gain	0	0.0	100.0	1.0	50.0			Controls the distortion amount
P	03000029	1	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
E	0300002A	Smooth Dist	DRV	Distortion	Based on the famous late-70's distortion pedal that is a favorite among pro guitarists and pedal modifiers, the Smooth Dist is truly a classic distortion model. It produces a distortion sound ranging from screaming loud to whisper soft. Of course, it faithfully reproduces the dynamics of your playing style.
P	0300002A	0	Gain	0	0.0	100.0	1.0	50.0			Controls the distortion amount
P	0300002A	1	Tone	0	0.0	100.0	1.0	50.0			Controls the effect tone
P	0300002A	2	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
E	0300002B	Black Tail	DRV	Distortion	Here is another dirt pedal that changed the rules. Based on the ProCo™ RAT2* distortion pedal (early LM308 op-amp version), Black Tail brings you the real underground rock scene. Sweet overdrives, grinding rhythms, roaring solos – Black Tail cashes in with authority and power. Same as the original, Black Tail features the legendary FILTER control: Turn it clockwise to cut off the high end, turn it counterclockwise to allow the natural brightness of your instrument through.
P	0300002B	0	Gain	0	0.0	100.0	1.0	50.0			Controls the distortion amount
P	0300002B	1	Filter	0	0.0	100.0	1.0	50.0			Counterclockwise controls the effect tone
P	0300002B	2	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
E	0300002D	Governor	DRV	Distortion	Based on the legendary Marshall® The Guv'Nor* distortion pedal which was well known for its high quality and iconic British distortion tones, it recreated the world-famous drive sound of a classic Marshall® stack at full tilt.
P	0300002D	0	Gain	0	0.0	100.0	1.0	50.0			Controls the distortion amount
P	0300002D	1	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0300002D	2	Bass	0	0.0	100.0	1.0	50.0			
P	0300002D	3	Middle	0	0.0	100.0	1.0	50.0			
P	0300002D	4	Treble	0	0.0	100.0	1.0	50.0			
E	0300002E	Shredder	DRV	Distortion	The Shredder is based on the legendary Marshall® Shred Master* distortion pedal, the one well known for used by Radiohead's Jonny Greenwood to create his twisted distortion walls.
P	0300002E	0	Gain	0	0.0	100.0	1.0	50.0			Controls the distortion amount
P	0300002E	1	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0300002E	2	Bass	0	0.0	100.0	1.0	50.0			
P	0300002E	3	Contour	0	0.0	100.0	1.0	50.0			
P	0300002E	4	Treble	0	0.0	100.0	1.0	50.0			
E	03000030	Crunchist	DRV	Distortion	Based on the MI Audio® Crunch Box®*, this model brings you high-gain British amp distortion in a stompbox. Simple and straightforward, with just gain, tone, and volume control, the Crunchist distortion easily recreates the huge crunch of a British amp.
P	03000030	0	Gain	0	0.0	100.0	1.0	50.0			Controls the distortion amount
P	03000030	1	Tone	0	0.0	100.0	1.0	50.0			Controls the effect tone
P	03000030	2	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
E	03000031	Metaland	DRV	Distortion	Metaland Distortion provides an insanely heavy distortion with edgy highs, powerful mids and heavy lows. Inspired by the world's most popular heavy metal distortion pedal, the Metaland is definitely an extreme "dirt wall" creator.
P	03000031	0	Gain	0	0.0	100.0	1.0	50.0			Controls the distortion amount
P	03000031	1	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
P	03000031	2	Bass	0	0.0	100.0	1.0	50.0			
P	03000031	3	Middle	0	0.0	100.0	1.0	50.0			
P	03000031	4	Mid Freq	0	0.0	100.0	1.0	50.0			Controls the range of middle frequency
P	03000031	5	Treble	0	0.0	100.0	1.0	50.0			
E	03000032	Rebel	DRV	Distortion	Go and get your riot gear! Rebel is based on the famous Suhr® Riot Distortion™* pedal, characterized by massive distortion that maintains touch sensitivity. Now you've got an authoritative shredding and riffing machine just a kick away!
P	03000032	0	Gain	0	0.0	100.0	1.0	50.0			Controls the gain amount
P	03000032	1	Tone	0	0.0	100.0	1.0	50.0			Controls the effect tone
P	03000032	2	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
P	03000032	3	Mode	2	0.0	2.0	1.0	0.0	Natural|Modern|Vintage		Selects from three different sound
E	03000036	Pleximaker	DRV	Distortion	Here's another great 80s lead sound: Based on the famous Wampler® Plexitortion* pedal, this Pleximaker does
P	03000036	0	Gain	0	0.0	100.0	1.0	50.0			Controls the distortion amount
P	03000036	1	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
P	03000036	2	Bass	0	0.0	100.0	1.0	50.0			
P	03000036	3	Middle	0	0.0	100.0	1.0	50.0			
P	03000036	4	Treble	0	0.0	100.0	1.0	50.0			
P	03000036	5	Mode	2	0.0	1.0	1.0	0.0	Vintage|Modern		Selects from two different sound
E	03000037	Panama Lead	DRV	Distortion	The Panama Lead is a distortion model inspired by the legendary "brown sound" amp. This distortion takes your brown lead all the way from raw to relentless.
P	03000037	0	Gain	0	0.0	100.0	1.0	50.0			Controls the distortion amount
P	03000037	1	Tone	0	0.0	100.0	1.0	50.0			Controls the effect tone
P	03000037	2	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
P	03000037	3	Tight	0	0.0	100.0	1.0	50.0			Controls the low bottom resonance
E	0300003F	Solid Steel	DRV	Bass	Solid Steel is a flexible drive pedal designed for bass. We voiced this one to deliver a rich driven bass sound. Use the Mode knob to select from 3 unique sound characters.
P	0300003F	0	Gain	0	0.0	100.0	1.0	50.0			Controls the overdrive amount
P	0300003F	1	Tone	0	0.0	100.0	1.0	50.0			Controls the effect tone
P	0300003F	2	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0300003F	3	Mode	2	0.0	2.0	1.0	0.0	Normal|Scoop|Edge		Selects from 3 different sound
P	0300003F	4	Blend	0	0.0	100.0	1.0	50.0			Controls the wet/dry signal ratio
E	03000040	Bass OD	DRV	Bass	If you're looking for an all-around bass driver, this is the one. Based on the widely used yellow bass driver, the Bass OD gives you a massive bass sound with super wide tonal flexibility.
P	03000040	0	Gain	0	0.0	100.0	1.0	50.0			Controls the distortion amount
P	03000040	1	Blend	0	0.0	100.0	1.0	50.0			Controls the wet/dry signal ratio
P	03000040	2	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
P	03000040	3	Bass	0	0.0	100.0	1.0	50.0			
P	03000040	4	Treble	0	0.0	100.0	1.0	50.0			
E	03000041	Bass Grinder HQ	DRV	Bass	Hotone's next-gen effect algorithms! Leading a qualitative leap in both hearing and playing. This bass preamp model is based on Tech 21® SansAmp® Bass Driver DI*. It boasts an exceptional dynamic range, enabling it to effortlessly produce bass tones ranging from powerful clean sounds to crushing distortions.
P	03000041	0	Level	0	0.0	100.0	1.0	50.0			Controls the effect output
P	03000041	1	Blend	0	0.0	100.0	1.0	50.0			Controls the wet/dry signal ratio
P	03000041	2	Drive	0	0.0	100.0	1.0	50.0			
P	03000041	3	Bass	0	0.0	100.0	1.0	50.0			
P	03000041	4	Treble	0	0.0	100.0	1.0	50.0			
P	03000041	5	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom Fuzz
E	03000044	Behemoth M	DRV	Bass	The Behemoth M is based on the famous Darkglass® Microtubes B7K Analog Bass Preamp* pedal. This pedal can turn your whispering bass into a growling monster, all while preserving the clarity. Onboard EQ gives you wide tonal flexibility.
P	03000044	0	Gain	0	0.0	100.0	1.0	50.0			Controls the overdrive amount
P	03000044	1	Blend	0	0.0	100.0	1.0	50.0			Controls the wet/dry signal ratio
P	03000044	2	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output Low/Low Mid/High Mid/Treble: 4-band EQ that controls the effect tone
P	03000044	3	Low	0	0.0	100.0	1.0	50.0			
P	03000044	4	Low Mid	0	0.0	100.0	1.0	50.0			
P	03000044	6	High Mid	0	0.0	100.0	1.0	50.0			
P	03000044	8	Treble	0	0.0	100.0	1.0	50.0			
P	03000044	9	Attack	2	0.0	2.0	1.0	2.0	Cut|Boost|Flat		Boosts/cuts high frequency amount
E	03000050	Prince of Drive	DRV	Overdrive	Prince of Drive is based on the famous Analog.Man™ Prince of Tone* overdrive pedal, one of the best transparent overdrive pedals.
P	03000050	0	Gain	0	0.0	100.0	1.0	50.0			Controls the gain amount
P	03000050	1	Tone	0	0.0	100.0	1.0	50.0			Tone: Controls the effect tone
P	03000050	2	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
P	03000050	3	Mode	2	1.0	3.0	1.0	1.0	Clean|OD|Dist		Select from 3 different modes
P	03000050	4	HF Trim	0	0.0	100.0	1.0	0.0			Controls the effect presence
E	03000051	Basshammer	DRV	Bass	Basshammer is based on the famous Aguilar® Tone Hammer* Bass Preamp* pedal, a great swiss army knife for modern bassists.
P	03000051	0	Gain	0	0.0	100.0	1.0	50.0			Controls the gain amount
P	03000051	1	Master	0	0.0	100.0	1.0	50.0			Controls the effect output
P	03000051	2	Bass	0	0.0	100.0	1.0	50.0			
P	03000051	3	Middle	0	0.0	100.0	1.0	50.0			
P	03000051	4	Mid Freq	0	0.0	100.0	1.0	50.0			Controls the range of middle frequency
P	03000051	5	Treble	0	0.0	100.0	1.0	50.0			
P	03000051	6	Drive	3	0.0	1.0	1.0	0.0	Off|On		Turn on for extra gain stage AMP Clean
E	03000052	Fryman Dist	DRV	Distortion	This model is based on a famous dirt box recreating the iconic boutique UK-style hi-gain "Brown Eye" tone with versatility.
P	03000052	0	Gain	0	0.0	100.0	1.0	50.0			Controls the gain amount
P	03000052	1	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
P	03000052	2	Bass	0	0.0	100.0	1.0	50.0			
P	03000052	3	Treble	0	0.0	100.0	1.0	50.0			
P	03000052	4	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	03000052	5	Tight	0	0.0	100.0	1.0	50.0			Controls the low bottom resonance Bass
E	03000053	Face Fuzz Ge	DRV	Fuzz	This model recreates the sound of a Dunlop® Fuzz Face®* (with Germanium transistors) with advanced modeling methods.
P	03000053	0	Fuzz	0	0.0	100.0	1.0	50.0			Controls the gain amount
P	03000053	1	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output Distortion
E	03000054	Noble Drive	DRV	Overdrive	This model is based on Nobels® ODR-1 Natrual Overdrive*, a must-have among countless session musicians like Tom Bukovac, Jerry Donahue, John Shanks, and more.
P	03000054	0	Drive	0	0.0	100.0	1.0	50.0			Controls the gain amount
P	03000054	1	Spectrum	0	0.0	100.0	1.0	50.0			Boosts/cuts both bass and treble frequency
P	03000054	2	Level	0	0.0	100.0	1.0	50.0			Controls the effect output
E	04000000	Aozora Chorus	MOD	Chorus	Based on the legendary Arion?SCH-1 Stereo Chorus* pedal, this Aozora chorus brings you a beautiful 80s vibe, everything from classic chorus to killer rotary effects. Clapton and Landau loved this sound. You can use Tap Tempo function to control the effect speed by turning on the Sync switch. When the Sync switch is on, turn the Rate knob to set a proper tap divide value. The default value is 1/4 (no division).
P	04000000	0	Depth	0	0.0	100.0	1.0	50.0			Controls the chorus depth
P	04000000	1	Rate	0	0.1	10.0	0.01	0.5		Hz	Controls the chorus speed
P	04000000	2	Tone	0	0.0	100.0	1.0	50.0			Controls the effect tone
P	04000000	3	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
E	04000001	Grand Choruium	MOD	Chorus	Based on the chorus mode of legendary 1970s ensemble chorus pedal, the Grand Choruium provides that timeless dreamy, warm, shimmering vintage analog chorus sound that musicians dream of. You can use Tap Tempo function to control the effect speed by turning on the Sync switch. When the Sync switch is on, turn the Rate knob to set a proper tap divide value. The default value is 1/4 (no division).
P	04000001	0	Depth	0	0.0	100.0	1.0	50.0			Controls the chorus depth
P	04000001	1	Rate	0	0.1	10.0	0.01	0.5		Hz	Controls the chorus speed
P	04000001	2	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	04000001	3	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
E	04000002	Liquid C	MOD	Chorus	Based on the legendary 4-button stereo chorus pedal, this Liquid C is more of a "dimension expander" than a chorus effect. Offering 4 finely tuned modes, this model adds unique spatial elements and subtle modulations to which nothing can compare.
P	04000002	0	Mode	2	0.0	3.0	1.0	1.0	1|2|3|4		Select from 4 different chorus modes
E	04000008	Bass Chorus	MOD	Chorus	This vintage-voiced chorus model is based on the famous ensemble chorus unit that tuned for bass players. Like its cousin, the Choruium B gives you a pure, lush tone. Individual effect level control offers more flexibility for bass. You can use Tap Tempo function to control the effect speed by turning on the Sync switch. When the Sync switch is on, turn the Rate knob to set a proper tap divide value. The default value is 1/4 (no division).
P	04000008	0	Depth	0	0.0	100.0	1.0	50.0			Controls the vibrato depth
P	04000008	1	Rate	0	0.1	10.0	0.01	0.5		Hz	Controls the vibrato rate
P	04000008	2	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	04000008	3	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
E	0400000C	Liquid Dream	MOD	Chorus	This model is based on the legendary Voodoo Lab?Analog Chorus* pedal. Offering you warm, organic sound and lush harmonics, it has become the standard by which all chorus pedals are measured. Fine tune the two parameters to get your own sound, from subtle doubling to sweet rotation! You can use Tap Tempo function to control the effect speed by turning on the Sync switch. When the Sync switch is on, turn the Rate knob to set a proper tap divide value. The default value is 1/4 (no division).
P	0400000C	0	Depth	0	0.0	100.0	1.0	50.0			Selects the chorus depth from deep to shallow
P	0400000C	1	Rate	0	0.1	10.0	0.01	0.5		Hz	Controls the chorus speed
P	0400000C	2	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
E	0400000F	3D Chorus	MOD	Chorus	This is a multi-dimensional chorus model with independent depth controls for each audio channel (center, left and right). This super lush model will give you the real 3D experience for your ears (especially on stereo sound systems!). You can use Tap Tempo function to control the effect speed by turning on the Sync switch. When the Sync switch is on, turn the Rate knob to set a proper tap divide value. The default value is 1/4 (no division).
P	0400000F	0	Mix	0	0.0	100.0	1.0	50.0			Controls the wet/dry signal ratio
P	0400000F	1	Rate	0	0.1	10.0	0.01	0.5		Hz	Controls the chorus speed
P	0400000F	2	Filter	0	0.0	100.0	1.0	50.0			Controls the effect tone
P	0400000F	3	Depth L	0	0.0	100.0	1.0	50.0			
P	0400000F	4	Depth C	0	0.0	100.0	1.0	50.0			
P	0400000F	5	Depth R	0	0.0	100.0	1.0	50.0			
P	0400000F	6	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off Flanger
E	04000011	Flanger	MOD	Flanger	This model produces the classic flanging effect originally achieved by manually, independently varying the speed of two tape recorders with the same program material. It produces a rich, natural flanging tone. You can use Tap Tempo function to control the effect speed by turning on the Sync switch. When the Sync switch is on, turn the Rate knob to set a proper tap divide value. The default value is 1/4 (no division).
P	04000011	0	Depth	0	0.0	100.0	1.0	50.0			Controls the flanger depth
P	04000011	1	Rate	0	0.1	10.0	0.01	0.5		Hz	Controls the flanger speed
P	04000011	2	Pre Delay	0	0.0	100.0	1.0	50.0			Controls the pre delay time
P	04000011	3	Feedback	0	0.0	100.0	1.0	50.0			Controls the amount of feedback
P	04000011	4	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
E	04000012	Bass Flanger	MOD	Flanger	This model achieves the classic flanging effect for bass players. It produces a rich, natural flanging tone. You can use Tap Tempo function to control the effect speed by turning on the Sync switch. When the Sync switch is on, turn the Rate knob to set a proper tap divide value. The default value is 1/4 (no division).
P	04000012	0	Depth	0	0.0	100.0	1.0	50.0			Controls the flanger depth
P	04000012	1	Rate	0	0.1	10.0	0.01	0.5		Hz	Controls the flanger speed
P	04000012	2	Pre Delay	0	0.0	100.0	1.0	50.0			Controls the pre delay time
P	04000012	3	Feedback	0	0.0	100.0	1.0	50.0			Controls the amount of feedback
P	04000012	4	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
E	04000013	Neg Flanger	MOD	Flanger	This model produces a flanger effect with negative feedback, sounds like deep in the water, very unique flanging tone. You can use Tap Tempo function to control the effect speed by turning on the Sync switch. When the Sync switch is on, turn the Rate knob to set a proper tap divide value. The default value is 1/4 (no division).
P	04000013	0	Depth	0	0.0	100.0	1.0	50.0			Controls the flanger depth
P	04000013	1	Rate	0	0.1	10.0	0.01	0.5		Hz	Controls the flanger speed
P	04000013	2	Pre Delay	0	0.0	100.0	1.0	50.0			Controls the pre delay time
P	04000013	3	Feedback	0	0.0	100.0	1.0	50.0			Controls the amount of feedback
P	04000013	4	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
E	04000014	Trem Flanger	MOD	Flanger	This model blended a classic flanging tone with a normal tremolo effect, you can adjust the flanger and tremolo parameters separately to get a distinctive sound. You can use Tap Tempo function to control the effect speed by turning on the Flg/Trm Sync switch. When the switch is on, turn the Flg/Trm Rate knob to set a proper tap divide value. The default value is 1/4 (no division).
P	04000014	0	Flg Depth	0	0.0	100.0	1.0	50.0			Controls the flanger depth
P	04000014	1	Flg Rate	0	0.1	10.0	0.01	0.5		Hz	Controls the flanger speed
P	04000014	2	Feedback	0	0.0	100.0	1.0	50.0			Controls the flanger feedback amount
P	04000014	3	Trm Depth	0	0.0	100.0	1.0	50.0			Controls the tremolo depth
P	04000014	4	Trm Rate	0	0.1	10.0	0.01	0.5		Hz	Controls the tremolo speed
P	04000014	5	Flg Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches flanger Tap Tempo sync on/off
P	04000014	6	Trm Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches tremolo Tap Tempo sync on/off Vibrato
E	04000015	Pulser	MOD	Vibrato	The Pulser is a rebirth of the super rare all-analog vintage vibrato pedal, which gives you a classic vibrato sound with true analog warmth. With simple DEPTH and RATE controls, it's easy to tweak your own unique texture, from slight vibes to a full-on wobble. You can use Tap Tempo function to control the effect speed by turning on the Sync switch. When the Sync switch is on, turn the Rate knob to set a proper tap divide value. The default value is 1/4 (no division).
P	04000015	0	Depth	0	0.0	100.0	1.0	50.0			Controls the vibrato depth
P	04000015	1	Rate	0	0.1	10.0	0.01	0.5		Hz	Controls the vibrato rate
P	04000015	2	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
E	04000016	Grand Vibrato	MOD	Vibrato	Based on the vibrato mode of legendary 1970s ensemble chorus pedal, the Grand Vibrato provides that timeless dreamy, warm, shimmering vintage analog vibrato sound that musicians dream of. You can use Tap Tempo function to control the effect speed by turning on the Sync switch. When the Sync switch is on, turn the Rate knob to set a proper tap divide value. The default value is 1/4 (no division).
P	04000016	0	Depth	0	0.0	100.0	1.0	50.0			Controls the vibrato depth
P	04000016	1	Rate	0	0.1	10.0	0.01	0.5		Hz	Controls the vibrato rate
P	04000016	2	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	04000016	3	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
E	04000017	Vibrato	MOD	Vibrato	This model is a typical vibrato effect with a wide controllable range. Use the Depth knob to vary the pitch, use the Rate knob to control the modulation speed. You can use Tap Tempo function to control the effect speed by turning on the Sync switch. When the Sync switch is on, turn the Rate knob to set a proper tap divide value. The default value is 1/4 (no division).
P	04000017	0	Depth	0	0.0	100.0	1.0	50.0			Controls the vibrato depth
P	04000017	1	Rate	0	0.1	10.0	0.01	0.5		Hz	Controls the vibrato speed
P	04000017	2	Output	0	0.0	100.0	1.0	50.0			Controls the effect level
P	04000017	3	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
E	04000018	Vibrato T	MOD	Vibrato	This is a special vibrato effect with dynamic depth control, which lets you create touch-sensitive pitch modulation. Use the Rate knob to control the modulation speed; use the Sens knob to fine tune the sensitivity. You can use Tap Tempo function to control the effect speed by turning on the Sync switch. When the Sync switch is on, turn the Rate knob to set a proper tap divide value. The default value is 1/4 (no division).
P	04000018	0	Sens	0	0.0	100.0	1.0	50.0			Controls the effect sensitivity
P	04000018	1	Rate	0	0.1	10.0	0.01	0.5		Hz	Controls the vibrato speed
P	04000018	2	Output	0	0.0	100.0	1.0	50.0			Controls the effect level
P	04000018	3	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off Phaser
E	04000019	90 Phaser	MOD	Phaser	The 90 Phaser recreates the warm, rich analog phase sound of the legendary MXR?M101 Phase 90* pedal. Born in 1974, the one-knob orange phaser is an icon that has found a place on millions of pedal boards for over four decades. You can use Tap Tempo function to control the effect speed by turning on the Sync switch. When the Sync switch is on, turn the Rate knob to set a proper tap divide value. The default value is 1/4 (no division).
P	04000019	0	Rate	0	0.1	10.0	0.01	0.5		Hz	Controls the phaser speed
P	04000019	1	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
E	0400001A	Green Phaser	MOD	Phaser	This Green Phaser produces a sharp phase effect with a wide range from very slow to fast speed. This unique phasing sound has become popular among lots of musicians since 1977. You can use Tap Tempo function to control the effect speed by turning on the Sync switch. When the Sync switch is on, turn the Rate knob to set a proper tap divide value. The default value is 1/4 (no division).
P	0400001A	0	Depth	0	0.0	100.0	1.0	50.0			Controls the phaser depth
P	0400001A	1	Rate	0	0.1	10.0	0.01	0.5		Hz	Controls the phaser speed
P	0400001A	2	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
E	0400001B	Stone Phaser	MOD	Phaser	The Stone Phaser is based on the legendary and extremely rare 1970s Electro-Harmonix?Small Stone phase shifter* pedal. This original is one of the best analog phaser sounds in the history of music and can be heard on countless rock recordings. You can use Tap Tempo function to control the effect speed by turning on the Sync switch. When the Sync switch is on, turn the Rate knob to set a proper tap divide value. The default value is 1/4 (no division).
P	0400001B	0	Color	2	0.0	1.0	1.0	0.0	Warm|Sharp		Selects the phaser sound character from warm to sharp
P	0400001B	1	Rate	0	0.1	10.0	0.01	0.5		Hz	Controls the phaser speed
P	0400001B	2	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
E	0400001D	Notch Phaser	MOD	Phaser	This model might be the craziest phaser ever – A phaser with 3 notch parameters! The 3 subtle Notch knobs will bring you lots of phasing combos from vintage, warm sounding to modern, sharp sounding. Create your own inspiration! You can use Tap Tempo function to control the effect speed by turning on the Sync switch. When the Sync switch is on, turn the Rate knob to set a proper tap divide value. The default value is 1/4 (no division).
P	0400001D	0	Depth	0	0.0	100.0	1.0	50.0			Controls the phaser depth
P	0400001D	1	Rate	0	0.1	10.0	0.01	0.5		Hz	Controls the phaser speed
P	0400001D	2	Level	0	0.0	100.0	1.0	50.0			Controls the effect level
P	0400001D	3	Notch 1	0	0.0	100.0	1.0	25.0			
P	0400001D	4	Notch 2	0	0.0	100.0	1.0	50.0			
P	0400001D	5	Notch 3	0	0.0	100.0	1.0	70.0			
P	0400001D	6	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
E	0400001E	Pan Phaser	MOD	Phaser	This is a special phaser that combines tremolo/pan variations. Featuring subtle, bright phasing tone and smooth panning tone, you get some seriously trippy psychedelic mojo here. You can use Tap Tempo function to control the effect speed by turning on the Phs/Pan Sync switches. When the switch is on, turn the Pan/Phaser Rate knob to set a proper tap divide value. The default value is 1/4 (no division).
P	0400001E	0	Phaser Depth	0	0.0	100.0	1.0	50.0			Controls the phaser depth
P	0400001E	1	Phaser Rate	0	0.1	10.0	0.01	0.5		Hz	Controls the phaser speed
P	0400001E	2	Pan Depth	0	0.0	100.0	1.0	50.0			Controls the tremolo depth (using mono output) or panning depth (using stereo output)
P	0400001E	3	Pan Rate	0	0.1	10.0	0.01	0.5		Hz	Controls the tremolo speed (using mono output) or panning speed (using stereo output)
P	0400001E	4	Phs Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches phaser Tap Tempo sync on/off
P	0400001E	5	Pan Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches tremolo/pan Tap Tempo sync on/off
E	0400001F	Minivibe	MOD	Phaser	This model delivers a lush rotating effect that simulates 1960s rotary speakers. Based on the Voodoo Lab?Micro Vibe*, it gives you the pure, "psychedelic" vibe-y taste that guitar heroes like Hendrix and Gilmour loved. You can use Tap Tempo function to control the effect speed by turning on the Sync switch. When the Sync switch is on, turn the Rate knob to set a proper tap divide value. The default value is 1/4 (no division).
P	0400001F	0	Depth	0	0.0	100.0	1.0	50.0			Controls the effect depth
P	0400001F	1	Rate	0	0.1	10.0	0.01	0.5		Hz	Controls the effect speed
P	0400001F	2	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
E	04000020	Revolver	MOD	Phaser	The Revolver is based on the legendary vintage Shin-ei?Uni-Vibe? pedal. The Uni-Vibe? was designed to simulate the sound of a rotary speaker, but the "failed" attempt has been embraced as one of the most iconic effects in rock 'n' roll history. Kick it on and feel the legendary psycho sound of the Revolver! You can use Tap Tempo function to control the effect speed by turning on the Sync switch. When the Sync switch is on, turn the Rate knob to set a proper tap divide value. The default value is 1/4 (no division).
P	04000020	0	Depth	0	0.0	100.0	1.0	50.0			Controls the effect depth
P	04000020	1	Rate	0	0.1	10.0	0.01	0.5		Hz	Controls the effect speed
P	04000020	2	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
P	04000020	3	Mode	2	0.0	1.0	1.0	0.0	Chorus|Vibrato		Select from 2 different vibe modes: Chorus and Vibrato
P	04000020	4	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off Tremolo
E	04000021	Helicopter	MOD	Tremolo	This model is based on the legendary Demeter?TRM-1 Tremulator? tremolo pedal. Featuring deep, pulsing optical tremolo sound, it recreates the classic tremolo effect found on many vintage amps but with a greater range of speed and depth. You can use Tap Tempo function to control the effect speed by turning on the Sync switch. When the Sync switch is on, turn the Rate knob to set a proper tap divide value. The default value is 1/4 (no division).
P	04000021	0	Depth	0	0.0	100.0	1.0	50.0			Controls the tremolo depth
P	04000021	1	Rate	0	0.1	10.0	0.01	0.5		Hz	Controls the tremolo speed
P	04000021	2	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
E	04000029	Custom Trem	MOD	Tremolo	With 4 different waveforms to choose from, Custom Trem will be the all-star of all your tremolo pedals. The Color and Shape knobs ensure super wide tonal range and flavor. You can use Tap Tempo function to control the effect speed by turning on the Sync switch. When the Sync switch is on, turn the Rate knob to set a proper tap divide value. The default value is 1/4 (no division).
P	04000029	0	Depth	0	0.0	100.0	1.0	50.0			Controls the tremolo depth
P	04000029	1	Rate	0	0.1	10.0	0.01	0.5		Hz	Controls the tremolo speed
P	04000029	2	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
P	04000029	3	Color	0	0.0	100.0	1.0	50.0			Controls the tremolo tone
P	04000029	4	Shape	2	0.0	3.0	1.0	0.0	Sine|Triangle|Square|Sawtooth		Selects the waveforms from sine wave, triangle wave, square wave and sawtooth wave
P	04000029	5	Bias	0	0.0	100.0	1.0	50.0			Controls the bias/offset of different waveforms
P	04000029	6	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off Rotary
E	0400002A	Rotary	MOD	Rotary	This model is a rotary speaker simulator with detailed control, bringing you the legendary tone adapted by lots of rock legends. You can use Tap Tempo function to control the effect speed by turning on the Sync switch. When the Sync switch is on, turn the Bass/Horn Speed knobs to set a proper tap divide value. The default value is 1/4 (no division).
P	0400002A	0	Mix	0	0.0	100.0	1.0	50.0			Controls the wet/dry signal ratio
P	0400002A	1	Bass Speed	0	0.09	16.0	0.01	0.25		Hz	
P	0400002A	2	B. Intensity	0	0.0	100.0	1.0	100.0			
P	0400002A	3	Horn Speed	0	0.09	16.0	0.01	0.5		Hz	
P	0400002A	4	H. Intensity	0	0.0	100.0	1.0	100.0			
P	0400002A	5	Balance	0	0.0	100.0	1.0	50.0			Controls the bass/horn sound balance
P	0400002A	6	Pan	0	0.0	100.0	1.0	50.0			Controls the effect L/R panning
P	0400002A	7	Tone	0	0.0	100.0	1.0	50.0			Controls the effect tone
P	0400002A	8	Bass Sync	3	0.0	1.0	1.0	0.0	Off|On		
P	0400002A	9	Horn Sync	3	0.0	1.0	1.0	0.0	Off|On		
E	0400002B	Classic Stereolizer	MOD	Expanding	This model is a stereo expander based on Precedence Effect which delays the right output a bit to create an expanded stereo sound.
P	0400002B	0	Width	0	0.0	100.0	1.0	50.0			Controls the stereo expansion width
P	0400002B	1	Phase Reverse	2	0.0	3.0	1.0	1.0	None|Left|Right|Both		Switches phase reversing on/off on each channel
P	0400002B	2	Level L	0	0.0	100.0	1.0	50.0			
P	0400002B	3	Level R	0	0.0	100.0	1.0	50.0			
P	0400002B	4	Output	0	0.0	100.0	1.0	50.0			Controls the overall output
E	0400002C	Modern Stereolizer	MOD	Expanding	This model is a stereo expander based on modern methods which creates an expanded stereo sound without phasing problems. Please note we don't recommend to apply this with one side of a stereo output of an effect module.
P	0400002C	0	Width	0	0.0	100.0	1.0	100.0			Controls the stereo expansion width
P	0400002C	1	Depth	0	0.0	100.0	1.0	50.0			Controls the effect depth
P	0400002C	2	Low Cut	0	0.0	100.0	1.0	50.0			
P	0400002C	3	High Cut	0	0.0	100.0	1.0	50.0			
P	0400002C	4	Output	0	0.0	100.0	1.0	50.0			Controls the overall output
E	0400002D	Sweller	MOD	Slow Attack	This model is auto swell effect that creating a violin-like tone. Two parameters make it simple.
P	0400002D	0	Attack	0	80.0	4000.0	1.0	1000.0		ms	Controls how fast the effect swells the input signal
P	0400002D	1	Curve	2	0.0	2.0	1.0	0.0	Line|Exp|Log		Selects the volume swell curve
P	0400002D	2	Side Chain	0	0.0	10.0	1.0	0.0			Selects side chain key input source; please set this parameter carefully to match the actual input you're using, or the effect may not work properlly: -Input L/R: Input jacks -FX RTN L/R: FX Loop return jack -Prev FX: Output signal of previous effect slot -USB OUT 3-8: USB output 3-8; when reamping, set up according to the USB output channel you're using Special
E	0400002E	Stereo Expander	MOD	Expanding	This is a virtual soundstage creator for expanding stereo dimensions. We recommend using this effect after an effect with stereo outputs (e.g. stereo delays and reverbs).
P	0400002E	1	Gain	0	-24.0	0.0	0.1	0.0		dB	Controls the gain amount
P	0400002E	2	Width	0	0.0	300.0	1.0	200.0		%	Controls the stereo expansion width Slow Attack
E	04000034	Freeze	MOD	Special	This is a sound freeze/infinite sustain effect, capable of holding the sound activated at the moment of activation. You can use the footswitch's effects slot function to activate the freeze effect.
P	04000034	0	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output volume
P	04000034	1	Attack	0	0.0	1000.0	1.0	200.0		ms	Controls the speed of the effect volume fade-in
P	04000034	2	Release	0	0.0	3000.0	1.0	400.0		ms	Controls the speed of the effect volume fade-out
P	04000034	3	Activate	3	0.0	1.0	1.0	0.0	Off|On		Effect activation switch; each time Freeze effect is selected, Activate will default to off, and when switching to Scene 1, Activate will also default to remain off; when any footswitch function is set to effects slot function and associated with the effect slot containing the Freeze effect, this footswitch will directly control the Activate on/off switch rather than the effect module on/off switch
P	04000034	4	Momentary	3	0.0	1.0	1.0	0.0	Off|On		
P	04000034	5	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		Switches the effect resolution. When selecting "High", it is recommended to place this effect's module at the front end of the effects chain for use DLY
E	04000035	Feedback	MOD	Special	
P	04000035	0	Volume	0	0.0	100.0	1.0	50.0			
P	04000035	1	Attack	0	20.0	4000.0	1.0	500.0		ms	
P	04000035	2	Type	2	0.0	6.0	1.0	2.0	Sub|1st|2nd|3rd|5th|NAT LOW|NAT High		
P	04000035	3	Dry	3	0.0	1.0	1.0	1.0	Off|On		
P	04000035	4	Activate	3	0.0	1.0	1.0	1.0	Off|On		
P	04000035	5	Momentary	3	0.0	1.0	1.0	0.0	Off|On		
E	05000000	Clay Wah	WAH	Wah	This model is based on the legendary vintage VOX® Clyde McCoy®* wah pedal, reproducing the voice-y expressive wah tone. Assign the Position parameter to your expression pedal, turn the expression pedal on, and you'll hear the difference by moving the pedal back and forth.
P	05000000	0	Range	0	0.0	100.0	1.0	50.0			Controls the wah filter frequency range
P	05000000	1	Q	0	0.0	100.0	1.0	50.0			Controls the wah resonance (filter Q)
P	05000000	2	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
P	05000000	3	Position	0	0.0	100.0	1.0	50.0			Controls the wah pedal position (min=fully heel, max=fully toe)
E	05000001	Voxy Wah	WAH	Wah	This model is based on the VOX® V845* wah pedal, bringing you the heart and the soul of the golden wah-wah tone. Assign the Position parameter to your expression pedal, turn the expression pedal on, and you'll hear the difference by moving the pedal back and forth.
P	05000001	0	Range	0	0.0	100.0	1.0	50.0			Controls the wah filter frequency range
P	05000001	1	Q	0	0.0	100.0	1.0	50.0			Controls the wah resonance (filter Q)
P	05000001	2	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
P	05000001	3	Position	0	0.0	100.0	1.0	50.0			Controls the wah pedal position (min=fully heel, max=fully toe)
E	05000002	Voxy Wah+	WAH	Wah	
P	05000002	0	Range	0	0.0	100.0	1.0	50.0			
P	05000002	1	Q	0	0.0	100.0	1.0	50.0			
P	05000002	2	Volume	0	0.0	100.0	1.0	50.0			
P	05000002	3	Position	0	0.0	100.0	1.0	50.0			
E	05000003	Color Wah	WAH	Wah	This model is based on the vintage Colorsound® Wah-Wah* pedal, bringing you the heart and the soul of a golden British wah-wah tone. Assign the Position parameter to your expression pedal, turn the expression pedal on, and you'll hear the difference by moving the pedal back and forth.
P	05000003	0	Range	0	0.0	100.0	1.0	50.0			Controls the wah filter frequency range
P	05000003	1	Q	0	0.0	100.0	1.0	50.0			Controls the wah resonance (filter Q)
P	05000003	2	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
P	05000003	3	Position	0	0.0	100.0	1.0	50.0			Controls the wah pedal position (min=fully heel, max=fully toe)
E	05000004	Funky Wah	WAH	Wah	This model is inspired by the legendary "Shaft" sound, which is great for funky music. Assign the Position parameter to your expression pedal, turn the expression pedal on, and you'll hear the difference by moving the pedal back and forth.
P	05000004	0	Range	0	0.0	100.0	1.0	50.0			Controls the wah filter frequency range
P	05000004	1	Q	0	0.0	100.0	1.0	50.0			Controls the wah resonance (filter Q)
P	05000004	2	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
P	05000004	3	Position	0	0.0	100.0	1.0	50.0			Controls the wah pedal position (min=fully heel, max=fully toe)
E	05000005	Magic Wah	WAH	Wah	This model is based on the Morley® Power Wah*, bringing you the iconic Morley®* wah tone that was popular since 1970s. Assign the Position parameter to your expression pedal, turn the expression pedal on, and you'll hear the difference by moving the pedal back and forth.
P	05000005	0	Range	0	0.0	100.0	1.0	50.0			Controls the wah filter frequency range
P	05000005	1	Q	0	0.0	100.0	1.0	50.0			Controls the wah resonance (filter Q)
P	05000005	2	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
P	05000005	3	Position	0	0.0	100.0	1.0	50.0			Controls the wah pedal position (min=fully heel, max=fully toe)
E	05000006	Soul Press	WAH	Wah	This model is based on the WAH mode of our best-selling 3 in 1 mini pedal: Soul Press.Assign the Position parameter to your expression pedal, turn the expression pedal on, and you'll hear the difference by moving the pedal back and forth.
P	05000006	0	Range	0	0.0	100.0	1.0	50.0			Controls the wah filter frequency range
P	05000006	1	Q	0	0.0	100.0	1.0	50.0			Controls the wah resonance (filter Q)
P	05000006	2	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
P	05000006	3	Position	0	0.0	100.0	1.0	50.0			Controls the wah pedal position (min=fully heel, max=fully toe)
E	05000007	Bass Press	WAH	Wah	This model is a bass wah that based on the WAH mode of our best-selling 3 in 1 pedal: Bass Press.Assign the Position parameter to your expression pedal, turn the expression pedal on, and you'll hear the difference by moving the pedal back and forth.
P	05000007	0	Range	0	0.0	100.0	1.0	50.0			Controls the wah filter frequency range
P	05000007	1	Q	0	0.0	100.0	1.0	50.0			Controls the wah resonance (filter Q)
P	05000007	2	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
P	05000007	3	Position	0	0.0	100.0	1.0	50.0			Controls the wah pedal position (min=fully heel, max=fully toe)
E	05000008	Cry Wah	WAH	Wah	This model is based on the legendary Dunlop® CryBaby®* wah pedal, bringing you the iconic deep, rich tonal sweep. Assign the Position parameter to your expression pedal, turn the expression pedal on, and you'll hear the difference by moving the pedal back and forth.
P	05000008	0	Range	0	0.0	100.0	1.0	50.0			Selects from 6 wah filter frequency ranges
P	05000008	1	Q	0	0.0	100.0	1.0	50.0			Controls the wah resonance (filter Q)
P	05000008	2	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
P	05000008	3	Position	0	0.0	100.0	1.0	50.0			Controls the wah pedal position (min=fully heel, max=fully toe)
E	05000009	Cry Wah+	WAH	Wah	
P	05000009	0	Range	0	1.0	6.0	1.0	1.0			
P	05000009	1	Q	0	0.0	100.0	1.0	50.0			
P	05000009	2	Volume	0	0.0	100.0	1.0	50.0			
P	05000009	3	Position	0	0.0	100.0	1.0	50.0			
P	05000009	4	Boost Range	0	0.0	100.0	1.0	50.0			
P	05000009	5	Boost	3	0.0	1.0	1.0	0.0	Off|On		
E	0500000A	Petrus Wah	WAH	Wah	This model is based on the Dunlop® JP95 John Petrucci CryBaby®* wah pedal that customized on John Petrucci's demands. The built-in EQ is fixed to default. Assign the Position parameter to your expression pedal, turn the expression pedal on, and you'll hear the difference by moving the pedal back and forth.
P	0500000A	0	Range	0	0.0	100.0	1.0	50.0			Controls the wah filter frequency range
P	0500000A	1	Q	0	0.0	100.0	1.0	50.0			Controls the wah resonance (filter Q)
P	0500000A	2	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0500000A	3	Position	0	0.0	100.0	1.0	50.0			Controls the wah pedal position (min=fully heel, max=fully toe)
P	0500000A	4	EQ	3	0.0	1.0	1.0	1.0	Off|On		Switches built-in EQ on/off
E	0500000B	Sandman Wah	WAH	Wah	This model is based on the Dunlop® KH95 Kirk Hammett CryBaby®* wah pedal that customized on Kirk Hammett's demands. Assign the Position parameter to your expression pedal, turn the expression pedal on, and you'll hear the difference by moving the pedal back and forth.
P	0500000B	0	Range	0	0.0	100.0	1.0	50.0			Controls the wah filter frequency range
P	0500000B	1	Q	0	0.0	100.0	1.0	50.0			Controls the wah resonance (filter Q)
P	0500000B	2	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0500000B	3	Position	0	0.0	100.0	1.0	50.0			Controls the wah pedal position (min=fully heel, max=fully toe)
E	0500000C	Chili Wah	WAH	Wah	This model is based on the Ibanez® WH-10* wah pedal, producing a creamy 80's wah tone that beloved by RHCP's John Frusciante. Assign the Position parameter to your expression pedal, turn the expression pedal on, and you'll hear the difference by moving the pedal back and forth.
P	0500000C	0	Range	0	0.0	100.0	1.0	50.0			Controls the wah filter frequency range
P	0500000C	1	Q	0	0.0	100.0	1.0	50.0			Controls the wah resonance (filter Q)
P	0500000C	2	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0500000C	3	Position	0	0.0	100.0	1.0	50.0			Controls the wah pedal position (min=fully heel, max=fully toe)
P	0500000C	4	Mode	2	0.0	1.0	1.0	0.0	Guitar|Bass		Switches between guitar and bass modes
P	0500000C	5	Depth	0	0.0	100.0	1.0	50.0			Controls the wah filter intensity DRV Overdrive
E	06000000	FX Loop	FX LOOP	FX Loop	
P	06000000	0	Type	2	0.0	2.0	1.0	0.0	Mono (L)|Mono (R)|Stereo		
P	06000000	1	Send Level	0	-61.0	20.0	1.0	0.0		dB	Controls the output level to FX Loop Send jack
P	06000000	2	Return Level	0	-61.0	20.0	1.0	0.0		dB	Controls the FX Loop return jack input level
P	06000000	3	Mix	0	0.0	100.0	1.0	50.0			Controls the signal ratio between the FX loop signal and the signal coming from Ampero II Stage's signal chain; set it to 100 to use as a serial FX Loop VOL
E	06000001	FX Loop Send	FX SND	FX Loop	
P	06000001	0	Type	2	0.0	2.0	1.0	0.0	Mono (L)|Mono (R)|Stereo		
P	06000001	1	Send Level	0	-61.0	20.0	1.0	0.0		dB	Controls the output level to FX Loop Send jack
P	06000001	2	Thru Level	0	-61.0	20.0	1.0	0.0		dB	Controls the output level to Ampero II Stage's signal chain (or to the next effect module); set it to Mute to use as a serial FX Loop FX RTN
E	06000002	FX Loop Return	FX RTN	FX Loop	This is for FX Loop Return jack settings.
P	06000002	0	Type	2	0.0	2.0	1.0	0.0	Mono (L)|Mono (R)|Stereo		Selects the output type (channel)
P	06000002	1	Return Level	0	-61.0	20.0	1.0	0.0		dB	Controls the FX Loop return jack input level
P	06000002	2	Mix	0	0.0	100.0	1.0	50.0			Controls the signal ratio between the FX loop signal and the signal coming from Ampero II Stage's signal chain; set it to 100 to use as a serial FX Loop FX LOOP
E	06000003	Volume	VOL	Volume	This is a simple volume controller effect that acts like a volume pedal. Assign the Volume parameter to your expression pedal, turn the expression pedal on, and you can use it as a volume pedal.
P	06000003	0	Volume	0	0.0	100.0	1.0	100.0			Controls the effect output
E	06000004	Split (Mode I)	Split Mixer	Routing	
P	06000004	0	LEVEL TO A	0	0.0	100.0	1.0	100.0			
P	06000004	1	LEVEL TO B	0	0.0	100.0	1.0	100.0			
E	06000005	Mixer	Split Mixer	Routing	
P	06000005	0	A LEVEL	0	0.0	100.0	1.0	100.0			
P	06000005	1	A PAN	0	-50.0	50.0	1.0	0.0			
P	06000005	2	B LEVEL	0	0.0	100.0	1.0	100.0			
P	06000005	3	B PAN	0	-50.0	50.0	1.0	0.0			
P	06000005	4	B POLARITY	0	0.0	1.0	1.0	0.0			
P	06000005	5	MASTER	0	0.0	100.0	1.0	50.0			
P	06000005	6	MASTER SUM	0	0.0	1.0	1.0	0.0			
E	06000006	Split (Mode II)	Split Mixer	Routing	
P	06000006	0	LEVEL TO A	0	0.0	100.0	1.0	100.0			
P	06000006	1	BALANCE A	0	-50.0	50.0	1.0	0.0			
P	06000006	2	LEVEL TO B	0	0.0	100.0	1.0	100.0			
P	06000006	3	BALANCE B	0	-50.0	50.0	1.0	0.0			
E	07000000	Tweed Chap	AMP	Clean	The Tweed Chap is an amp simulator based on the sound characteristics of the legendary Fender® Tweed Champ* amp (5F1 version), an awesome little "practice amp" with huge tone. Crank it up you get the sweet "boxy" sound which made it popular in studios.
P	07000000	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	07000000	1	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
E	07000001	Tweed Lux	AMP	Clean	The Tweed Lux is an amp simulator based on the sound characteristics of the legendary Fender® Tweed Deluxe* amp (5E3 version, BRIGHT channel). Featuring rich, singing clean and juicy, luscious overdrive, the mysterious DELUXE amp with the TWEED cover can be found everywhere from studios to bedrooms.
P	07000001	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	07000001	1	Tone	0	0.0	100.0	1.0	50.0			Controls the effect tone
P	07000001	2	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
E	07000002	Tweed Prince	AMP	Clean	The Tweed Prince is an amp simulator based on one of the legendary studio
P	07000002	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	07000002	1	Tone	0	0.0	100.0	1.0	50.0			Controls the effect tone
P	07000002	2	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
E	07000003	Baseman Norm	AMP	Clean	This model is an amp simulator based on the sound characteristics of the legendary Fender® Bassman®* amp (5F6-A version, Normal channel), the American legend with a twangy top and fat bottom end. Originally designed for bass, it soon became popular among guitar players.
P	07000003	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	07000003	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	07000003	2	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	07000003	3	Bass	0	0.0	100.0	1.0	30.0			
P	07000003	4	Middle	0	0.0	100.0	1.0	50.0			
P	07000003	5	Treble	0	0.0	100.0	1.0	50.0			
E	07000004	Black Twin	AMP	Clean	The original clean sound. The Black Twin is based on the legendary Fender® '65 Twin Reverb®* amp. It provides a super clean, crystal-like sound with scooped mids, popularly known as the "Blackface Sound".
P	07000004	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	07000004	1	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	07000004	2	Bass	0	0.0	100.0	1.0	50.0			
P	07000004	3	Middle	0	0.0	100.0	1.0	40.0			
P	07000004	4	Treble	0	0.0	100.0	1.0	60.0			
P	07000004	5	Bright	3	0.0	1.0	1.0	1.0	Off|On		Switches extra brightness on/off
E	07000005	Black Deluxe	AMP	Clean	The Black Deluxe is an amp simulator based on the legendary Fender® Blackface Deluxe Reverb®* amp (Normal CH), providing you a more scooped "blackface" sound with chime-y highs. Plus, it's easier to crank up too!
P	07000005	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	07000005	1	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	07000005	2	Bass	0	0.0	100.0	1.0	50.0			
P	07000005	3	Treble	0	0.0	100.0	1.0	50.0			
E	07000006	Black Deluxe+	AMP	Clean	
P	07000006	0	Volume	0	0.0	100.0	1.0	20.0			
P	07000006	1	Output	0	0.0	100.0	1.0	50.0			
P	07000006	2	Bass	0	0.0	100.0	1.0	50.0			
P	07000006	3	Treble	0	0.0	100.0	1.0	50.0			
E	07000007	Black Prince	AMP	Clean	The Black Prince is an amp simulator based on the Fender® Blackface Princeton®* amp (AA964 version). Push it to the verge of breakup you'll find the fantastic tone beloved by lots of musicians.
P	07000007	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	07000007	1	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	07000007	2	Bass	0	0.0	100.0	1.0	50.0			
P	07000007	3	Treble	0	0.0	100.0	1.0	50.0			
E	07000008	Black Super	AMP	Clean	The Black Super is an amp simulator based on the Fender® Blackface Super Reverb®* amp (AB763 version), a huge sounding amp delivering you the lovely "blackface" chimes with enhanced treble and bass.
P	07000008	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	07000008	1	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	07000008	2	Bass	0	0.0	100.0	1.0	50.0			
P	07000008	3	Middle	0	0.0	100.0	1.0	40.0			
P	07000008	4	Treble	0	0.0	100.0	1.0	50.0			
P	07000008	5	Bright	3	0.0	1.0	1.0	1.0	Off|On		Switches extra brightness on/off
E	07000009	Black Vibra	AMP	Clean	The Black Vibra is an amp simulator based on the Fender® Blackface Vibroverb®* amp (AA763 version), which contributed a lot on SRV's iconic colossal tone. Plug in a classic ST-type guitar and you'll feel your Texas blood flooding!
P	07000009	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	07000009	1	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	07000009	2	Bass	0	0.0	100.0	1.0	50.0			
P	07000009	3	Treble	0	0.0	100.0	1.0	50.0			
P	07000009	4	Bright	3	0.0	1.0	1.0	1.0	Off|On		Switches extra brightness on/off
E	0700000A	Brown King Clean	AMP	Clean	The Brown King Clean is an amp simulator based on the Fender® Brownface Vibro-King®* amp (FAT switch off), one of Gary Clark Jr.'s favorite. It gives you a beautiful shimmering clean when turned down, and a serious touch- sensitive dirt when cranked up.
P	0700000A	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	0700000A	1	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0700000A	2	Bass	0	0.0	100.0	1.0	50.0			
P	0700000A	3	Middle	0	0.0	100.0	1.0	40.0			
P	0700000A	4	Treble	0	0.0	100.0	1.0	50.0			
E	0700000B	Brown Vibra	AMP	Clean	The Brown Vibra is an amp simulator based on the Fender® Brownface Vibrolux®* Amp (6G11 version), giving you a warmer, slightly dirtier Fender®* tone. It became a rock legend after Mark Knopfler used it to record the famous Sultan of the Swing album.
P	0700000B	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	0700000B	1	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0700000B	2	Bass	0	0.0	100.0	1.0	50.0			
P	0700000B	3	Treble	0	0.0	100.0	1.0	50.0			
E	0700000C	Brown Concert	AMP	Clean	The Brown Concert is an amp simulator based on the Fender® Brownface Concert®* Amp (6G12 version, Vibrato input), one of the crown jewels of vintage amps. The sound is pure, shimmering with lots of headroom. Of course you can also push it to the edge to get a mild, brown-ish overdrive.
P	0700000C	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	0700000C	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	0700000C	2	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0700000C	3	Bass	0	0.0	100.0	1.0	40.0			
P	0700000C	4	Treble	0	0.0	100.0	1.0	50.0			
E	0700000D	Silver Twin	AMP	Clean	The Silver Twin is based on a 1970's Fender® Silverface Twin Reverb®* amp (AC568 circuit, Vibrato input), giving you a different sculpting of the classic "Fender®* Tone" – a crystal-like sound with scooped mids and great headroom.
P	0700000D	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	0700000D	1	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0700000D	2	Bass	0	0.0	100.0	1.0	50.0			
P	0700000D	3	Middle	0	0.0	100.0	1.0	50.0			
P	0700000D	4	Treble	0	0.0	100.0	1.0	50.0			
E	0700000E	Silver Master	AMP	Clean	The Silver Master is based on the legendary Fender® Silverface Bandmaster®* amp (early AB763 version), which was treated as the "holy grail of Fender®* tone". Not much tweaking is needed - Just plug in, turn up the volume and feel the magic.
P	0700000E	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	0700000E	1	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0700000E	2	Bass	0	0.0	100.0	1.0	50.0			
P	0700000E	3	Treble	0	0.0	100.0	1.0	50.0			
P	0700000E	4	Bright	3	0.0	1.0	1.0	1.0	Off|On		Switches extra brightness on/off
E	0700000F	Superb Dual Clean	AMP	Clean	SUPERB retro tone. The Superb Dual Clean is based on the famous Supro® Dual-Tone 1624T* combo (CH 1). It produces the sweet 60s "stairway" scene replica, from bell-like cleans to gritty blues.
P	0700000F	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	0700000F	1	Tone	0	0.0	100.0	1.0	50.0			Controls the effect tone
P	0700000F	2	Output	0	0.0	100.0	1.0	50.0			Controls the master output
E	07000010	Voxy 15 TB	AMP	Clean	This model is an amp simulator based on the sound characteristics of a vintage VOX®* AC15* combo (with Top Boost), the little brother of the legendary VOX® AC30*, giving you the same British Invasion sound.
P	07000010	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	07000010	1	Tone Cut	0	0.0	100.0	1.0	60.0			Counterclockwise controls the effect tone
P	07000010	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output
P	07000010	3	Bass	0	0.0	100.0	1.0	50.0			
P	07000010	4	Treble	0	0.0	100.0	1.0	50.0			
E	07000011	Voxy 30HW Norm	AMP	Clean	This model is an amp simulator based on the sound characteristics of the VOX®* AC30HW* combo (Normal channel). As the UK music scene grew out of small pubs to later cross the Pond, almost everyone was using the combo amp covered with a diamond grill cloth, the legendary VOX® AC30*. This became the British Invasion sound.
P	07000011	0	Volume	0	0.0	100.0	1.0	20.0			Controls the output volume (post gain)
P	07000011	1	Tone Cut	0	0.0	100.0	1.0	60.0			Counterclockwise controls the effect tone
P	07000011	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output
P	07000011	3	Bright	3	0.0	1.0	1.0	0.0	Off|On		Switches extra brightness on/off
E	07000012	Hiway 103 Norm	AMP	Clean	This model is an amp simulator based on the sound characteristics of the legendary Hiwatt® DR103* amp head (NORMAL channel), which has proved itself through decades of rock history (think Gilmour, Townshend, et al.). Set it up for pure, powerful, transparent tone or crank it to get some rich British overdrive – you decide!
P	07000012	0	Volume	0	0.0	100.0	1.0	30.0			Controls the effect output and gain amount
P	07000012	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	07000012	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output
P	07000012	3	Bass	0	0.0	100.0	1.0	50.0			
P	07000012	4	Middle	0	0.0	100.0	1.0	50.0			
P	07000012	5	Treble	0	0.0	100.0	1.0	50.0			
E	07000013	Watchman	AMP	Clean	This is an amp simulator based on the Gibson® Scout* amp, a rare vintage amp with a smooth vintage clean sound.
P	07000013	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	07000013	1	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
E	07000014	Jazz Clean	AMP	Clean	The legendary Solid sound. Our Jazz Clean is based on the immaculate "JC clean" 2x12 solid-state jazz-amp combo. The pure transparent clean sound has ruled for more than four decades and remains incontestably reliable among pro musicians.
P	07000014	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output
P	07000014	1	Bass	0	0.0	100.0	1.0	50.0			
P	07000014	2	Middle	0	0.0	100.0	1.0	50.0			
P	07000014	3	Treble	0	0.0	100.0	1.0	50.0			
P	07000014	4	Bright	3	0.0	1.0	1.0	0.0	Off|On		Switches extra presence on/off
E	07000015	Emperor Clean	AMP	Clean	Meet the Emperor of Tone! Based on the Matchless™ Chieftain 212 combo* (clean sound), the Emperor features the rich harmonics and matchless sensitivity that made this amp a Class A legend.
P	07000015	0	Gain	0	0.0	100.0	1.0	20.0			Controls the gain amount (pre gain)
P	07000015	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	07000015	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	07000015	3	Bass	0	0.0	100.0	1.0	50.0			
P	07000015	4	Middle	0	0.0	100.0	1.0	50.0			
P	07000015	5	Treble	0	0.0	100.0	1.0	50.0			
E	07000016	Match 30 Clean	AMP	Clean	Match 30 Clean is based on the unbeatable Matchless" DC-30 combo* - one of the earliest boutique amps, which takes the legendary UK-style Class A sound to a new level.
P	07000016	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	07000016	1	Tone Cut	0	0.0	100.0	1.0	50.0			Counterclockwise controls the effect tone
P	07000016	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	07000016	3	Bass	0	0.0	100.0	1.0	50.0			
P	07000016	4	Treble	0	0.0	100.0	1.0	50.0			
E	07000017	Tang A30 Clean	AMP	Clean	The Tangerine A30 Clean is based on the famous Orange® AD30* amp head (CH 1), a 30-watt, vintage modern Class A model with Orange®*'s famous "juicy" sound. Adjust the GAIN knob to get the
P	07000017	0	Gain	0	0.0	100.0	1.0	20.0			Controls the gain amount (pre gain)
P	07000017	1	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	07000017	2	Bass	0	0.0	100.0	1.0	50.0			
P	07000017	3	Middle	0	0.0	100.0	1.0	50.0			
P	07000017	4	Treble	0	0.0	100.0	1.0	50.0			
E	07000019	Superstar Clean	AMP	Clean	The Superstar Clean is based on the clean channel of the famous Mesa/ Boogie® Lone Star®* combo, bringing you a punchy, shimmering twang with love and joy.
P	07000019	0	Gain	0	0.0	100.0	1.0	40.0			Controls the gain amount (pre gain)
P	07000019	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	07000019	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	07000019	3	Bass	0	0.0	100.0	1.0	50.0			
P	07000019	4	Middle	0	0.0	100.0	1.0	50.0			
P	07000019	5	Treble	0	0.0	100.0	1.0	50.0			
E	0700001A	Glacian Clean	AMP	Clean	Glacian Clean is based on the clean channel of the famous Bogner® Shiva* combo (20th anniversary version). Our replica reproduces the glassy hi-fi clean sound powered by a pair of KT88 power tubes. This is a super wide-open sound with immerse headroom, sensitive moods, and great low end response.
P	0700001A	0	Gain	0	0.0	100.0	1.0	20.0			Controls the gain amount (pre gain)
P	0700001A	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	0700001A	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	0700001A	3	Bass	0	0.0	100.0	1.0	50.0			
P	0700001A	4	Treble	0	0.0	100.0	1.0	50.0			
P	0700001A	5	Bright	3	0.0	1.0	1.0	0.0	Off|On		Switches extra brightness on/off
E	0700001B	Dr. 38 Clean	AMP	Clean	This model is based on one of Dr. Z®*'s
P	0700001B	0	Gain	0	0.0	100.0	1.0	20.0			Controls the output volume (pre gain)
P	0700001B	1	Tone Cut	0	0.0	100.0	1.0	50.0			Counterclockwise controls the effect tone
P	0700001B	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	0700001B	3	Bass	0	0.0	100.0	1.0	50.0			
P	0700001B	4	Middle	0	0.0	100.0	1.0	50.0			
P	0700001B	5	Treble	0	0.0	100.0	1.0	50.0			
E	0700001C	Dr. 66	AMP	Clean	This model is based on a famous Dr. Z®* model: the simple-but-powerful Dr. Z® Route 66* amp. Thanks to a pair of KT66 power tubes in the power amp, this amp can bring you an adorable creamy thick sound with lots of dynamics and definition.
P	0700001C	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	0700001C	1	Output	0	0.0	100.0	1.0	50.0			Controls the master output
P	0700001C	2	Bass	0	0.0	100.0	1.0	50.0			
P	0700001C	3	Treble	0	0.0	100.0	1.0	50.0			
E	0700001F	Pendragon Clean	AMP	Clean	The Pendragon Clean is based on the Normal channel of the famous Grindrod® Pendragon PG20C* combo (bright off), a masterpiece designed by tube amp guru Steve Grindrod, ex-chief designer of VOX®* & Marshall®*. Delivering you an authentic British tone that is warm and expressive, with some simple dialing you'll get in touch with the legendary UK rock'n'roll scenes. Turn up, stand back and you're ready to rock!
P	0700001F	0	Gain	0	0.0	100.0	1.0	20.0			Controls the gain amount (pre gain)
P	0700001F	1	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	0700001F	2	Bass	0	0.0	100.0	1.0	50.0			
P	0700001F	3	Middle	0	0.0	100.0	1.0	50.0			
P	0700001F	4	Treble	0	0.0	100.0	1.0	50.0			
E	07000020	Press Wrecker	AMP	Clean	The Press Wrecker is based on the legendary Trainwreck® Express* amp, a super-rare boutique amp created by Ken Fischer, brings you a high end Plexi-style sound that reacts extremely faithful to your fingers.
P	07000020	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	07000020	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	07000020	2	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	07000020	3	Bass	0	0.0	100.0	1.0	50.0			
P	07000020	4	Middle	0	0.0	100.0	1.0	50.0			
P	07000020	5	Treble	0	0.0	100.0	1.0	50.0			
P	07000020	6	Bright	3	0.0	1.0	1.0	0.0	Off|On		Switches extra brightness on/off
E	07000021	Pool Wrecker	AMP	Clean	The Pool Wrecker is based on the legendary Trainwreck® Liverpool* amp, a super-rare boutique amp created by Ken Fischer that reacts extremely faithful to your fingers. It creates a sound that mixes Plexi-style crunch with some Class-A chimes.
P	07000021	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	07000021	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	07000021	2	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	07000021	3	Bass	0	0.0	100.0	1.0	50.0			
P	07000021	4	Middle	0	0.0	100.0	1.0	50.0			
P	07000021	5	Treble	0	0.0	100.0	1.0	50.0			
P	07000021	6	Bright	3	0.0	1.0	1.0	0.0	Off|On		Switches extra brightness on/off
E	07000022	Hot Kitty Clean	AMP	Clean	Based on the 1st channel of the famous Bad Cat® Hot Cat 30* amp, the Hot Kitty Clean is a total Class A clean machine. The unique tone finds itself somewhere between British and USA territories with rich upper harmonics.
P	07000022	0	Gain	0	0.0	100.0	1.0	20.0			Controls the gain amount (pre gain)
P	07000022	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	07000022	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
E	07000023	Soloist 100 Clean	AMP	Clean	This model is an amp simulator based on the sound characteristics of the legendary Soldano® SLO100* amp head (NORMAL channel, clean sound), which set a benchmark for modern amps. The reason you find the sound so familiar is because you've been hearing it on gold records since 1987.
P	07000023	0	Gain	0	0.0	100.0	1.0	20.0			Controls the gain amount (pre gain)
P	07000023	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	07000023	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	07000023	3	Bass	0	0.0	100.0	1.0	50.0			
P	07000023	4	Middle	0	0.0	100.0	1.0	50.0			
P	07000023	5	Treble	0	0.0	100.0	1.0	50.0			
E	07000024	Baseman Bright	AMP	Drive	This model is an amp simulator based on the sound characteristics of the legendary Fender® Bassman®* amp (5F6-A version, Bright channel), the American legend with a twangy top and fat bottom end. Originally designed for bass, it soon became popular among guitar players.
P	07000024	0	Volume	0	0.0	100.0	1.0	30.0			Controls the effect output and gain amount
P	07000024	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	07000024	2	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	07000024	3	Bass	0	0.0	100.0	1.0	50.0			
P	07000024	4	Middle	0	0.0	100.0	1.0	50.0			
P	07000024	5	Treble	0	0.0	100.0	1.0	50.0			
E	07000026	Brown King Drive	AMP	Drive	The Brown King Drive is an amp simulator based on the Fender® Brownface Vibro- King®* amp (FAT switch on), one of Gary Clark Jr.'s favorite. It gives you a beautiful shimmering clean when turned down, and a serious touch-sensitive dirt when cranked up.
P	07000026	0	Volume	0	0.0	100.0	1.0	30.0			Controls the effect output and gain amount
P	07000026	1	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	07000026	2	Bass	0	0.0	100.0	1.0	50.0			
P	07000026	3	Middle	0	0.0	100.0	1.0	50.0			
P	07000026	4	Treble	0	0.0	100.0	1.0	50.0			
E	07000027	Voxy 30HW TB	AMP	Drive	This model is an amp simulator based on the sound characteristics of the VOX®* AC30HW* combo (Top Boost channel). As the UK music scene grew out of small pubs to later cross the Pond, almost everyone was using the combo amp covered with a diamond grill cloth, the legendary VOX® AC-30*. This became the British Invasion sound.
P	07000027	0	Volume	0	0.0	100.0	1.0	30.0			Controls the effect output and gain amount
P	07000027	1	Tone Cut	0	0.0	100.0	1.0	50.0			Counterclockwise controls the effect tone
P	07000027	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	07000027	3	Bass	0	0.0	100.0	1.0	50.0			
P	07000027	4	Treble	0	0.0	100.0	1.0	50.0			
P	07000027	5	Char	2	0.0	1.0	1.0	0.0	Cool|Hot		Selects from two sound characters: Cool (lower gain)/Hot (higher gain)
E	07000028	Superb Dual Drive	AMP	Drive	SUPERB retro tone.
P	07000028	0	Volume 1	0	0.0	100.0	1.0	50.0			
P	07000028	1	Tone 1	0	0.0	100.0	1.0	50.0			
P	07000028	2	Volume 2	0	0.0	100.0	1.0	50.0			
P	07000028	3	Tone 2	0	0.0	100.0	1.0	50.0			
P	07000028	4	Output	0	0.0	100.0	1.0	50.0			Controls the master output
E	07000029	Marshell Blues	AMP	Drive	This model is an amp simulator based on the sound characteristics of the legendary Marshall® 1958* combo nicknamed "18 Watter" or "Mini Bluesbreaker®*" amp, a serious blues engine with incredible smooth, fat sound and great dynamics. A must-have in your armory!
P	07000029	0	Volume	0	0.0	100.0	1.0	30.0			Controls the effect output and gain amount
P	07000029	1	Tone	0	0.0	100.0	1.0	50.0			Controls the effect tone
P	07000029	2	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
E	0700002A	Marshell 45	AMP	Drive	This Marshell 45 is an amp simulator based on the sound characteristics of the legendary Marshall® JTM 45* amp head (NORMAL channel). Born in 1962, it soon became popular among countless stars and quickly defined the '60s rock & blues sound.
P	0700002A	0	Volume	0	0.0	100.0	1.0	30.0			Controls the effect output and gain amount
P	0700002A	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	0700002A	2	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0700002A	3	Bass	0	0.0	100.0	1.0	50.0			
P	0700002A	4	Middle	0	0.0	100.0	1.0	50.0			
P	0700002A	5	Treble	0	0.0	100.0	1.0	50.0			
E	0700002B	Marshell 45+	AMP	Drive	
P	0700002B	0	Volume	0	0.0	100.0	1.0	30.0			
P	0700002B	1	Presence	0	0.0	100.0	1.0	50.0			
P	0700002B	2	Output	0	0.0	100.0	1.0	50.0			
P	0700002B	3	Bass	0	0.0	100.0	1.0	50.0			
P	0700002B	4	Middle	0	0.0	100.0	1.0	50.0			
P	0700002B	5	Treble	0	0.0	100.0	1.0	50.0			
E	0700002C	Marshell 45 Jump	AMP	Drive	This Marshell 45 Jump is an amp simulator based on the sound characteristics of the legendary Marshall® JTM 45* amp head with "Jump" connection. Born in 1962, it soon became popular among countless stars and quickly defined the '60s rock & blues sound.
P	0700002C	0	Volume 1	0	0.0	100.0	1.0	30.0			
P	0700002C	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	0700002C	2	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0700002C	3	Bass	0	0.0	100.0	1.0	50.0			
P	0700002C	4	Middle	0	0.0	100.0	1.0	50.0			
P	0700002C	5	Treble	0	0.0	100.0	1.0	50.0			
P	0700002C	6	Volume 2	0	0.0	100.0	1.0	50.0			
E	0700002D	Marshell 50	AMP	Drive	This is an amp simulator based on the sound characteristics of the legendary Marshall® JMP 50* amp head (NORMAL channel). No explanation necessary — The tone is as legendary as the music it helped to create.
P	0700002D	0	Volume	0	0.0	100.0	1.0	30.0			Controls the effect output and gain amount
P	0700002D	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	0700002D	2	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0700002D	3	Bass	0	0.0	100.0	1.0	50.0			
P	0700002D	4	Middle	0	0.0	100.0	1.0	50.0			
P	0700002D	5	Treble	0	0.0	100.0	1.0	50.0			
E	0700002E	Marshell 50+	AMP	Drive	
P	0700002E	0	Volume	0	0.0	100.0	1.0	30.0			
P	0700002E	1	Presence	0	0.0	100.0	1.0	50.0			
P	0700002E	2	Output	0	0.0	100.0	1.0	50.0			
P	0700002E	3	Bass	0	0.0	100.0	1.0	50.0			
P	0700002E	4	Middle	0	0.0	100.0	1.0	50.0			
P	0700002E	5	Treble	0	0.0	100.0	1.0	50.0			
E	0700002F	Marshell 50 Jump	AMP	Drive	This is an amp simulator based on the sound characteristics of the legendary Marshall® JMP 50* amp head with "Jump" connection. No explanation necessary — The tone is as legendary as the music it helped to create.
P	0700002F	0	Volume 1	0	0.0	100.0	1.0	30.0			
P	0700002F	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	0700002F	2	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0700002F	3	Bass	0	0.0	100.0	1.0	50.0			
P	0700002F	4	Middle	0	0.0	100.0	1.0	50.0			
P	0700002F	5	Treble	0	0.0	100.0	1.0	50.0			
P	0700002F	6	Volume 2	0	0.0	100.0	1.0	50.0			
E	07000030	Marshell SLP	AMP	Drive	Marshell SLP is an amp simulator based on the sound characteristics of the legendary Marshall® Super Lead 1959* amp head (Normal channel). No explanation necessary — The tone is as legendary as the music it helped to create. Since it has an extreme output (demanded by Pete Townshend!), we added a Output knob so you can take control.
P	07000030	0	Volume	0	0.0	100.0	1.0	30.0			Controls the effect output and gain amount
P	07000030	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	07000030	2	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	07000030	3	Bass	0	0.0	100.0	1.0	50.0			
P	07000030	4	Middle	0	0.0	100.0	1.0	50.0			
P	07000030	5	Treble	0	0.0	100.0	1.0	50.0			
E	07000031	Marshell SLP+	AMP	Drive	
P	07000031	0	Volume	0	0.0	100.0	1.0	30.0			
P	07000031	1	Presence	0	0.0	100.0	1.0	50.0			
P	07000031	2	Output	0	0.0	100.0	1.0	50.0			
P	07000031	3	Bass	0	0.0	100.0	1.0	50.0			
P	07000031	4	Middle	0	0.0	100.0	1.0	50.0			
P	07000031	5	Treble	0	0.0	100.0	1.0	50.0			
E	07000032	Marshell SLP Jump	AMP	Drive	Marshell SLP Jump is an amp simulator based on the sound characteristics of the legendary Marshall® Super Lead 1959* amp head with "Jump" connection. No explanation necessary — The tone is as legendary as the music it helped to create. Since it has an extreme output (demanded by Pete Townshend!), we added a Output knob so you can take control.
P	07000032	0	Volume 1	0	0.0	100.0	1.0	30.0			
P	07000032	1	Volume 2	0	0.0	100.0	1.0	50.0			
P	07000032	2	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	07000032	3	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	07000032	4	Bass	0	0.0	100.0	1.0	50.0			
P	07000032	5	Middle	0	0.0	100.0	1.0	50.0			
P	07000032	6	Treble	0	0.0	100.0	1.0	50.0			
E	07000035	Marshell 800	AMP	Drive	This model is an amp simulator based on the sound characteristics of the legendary Marshall® JCM800* amp head. Just think about the golden 1980's – a decade of heavy metal and THAT iconic, aggressive, crunchy BRITISH LEAD sound. Now the legend is back!
P	07000035	0	Gain	0	0.0	100.0	1.0	30.0			Controls the gain amount (pre gain)
P	07000035	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	07000035	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	07000035	3	Bass	0	0.0	100.0	1.0	50.0			
P	07000035	4	Middle	0	0.0	100.0	1.0	50.0			
P	07000035	5	Treble	0	0.0	100.0	1.0	50.0			
E	0700003C	Messe IIC+	AMP	Drive	The California Dream. This model is based on the legendary Mesa/Boogie® Mark II C+™* amp head (LEAD channel). Now you have one of
P	0700003C	0	Gain	0	0.0	100.0	1.0	30.0			Controls the gain amount
P	0700003C	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	0700003C	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	0700003C	3	Bass	0	0.0	100.0	1.0	50.0			
P	0700003C	4	Middle	0	0.0	100.0	1.0	50.0			
P	0700003C	5	Treble	0	0.0	100.0	1.0	50.0			
P	0700003C	7	Bass Shift	3	0.0	1.0	1.0	0.0	Off|On		
P	0700003C	8	Treble Shift	3	0.0	1.0	1.0	0.0	Off|On		
P	0700003C	9	Deep	3	0.0	1.0	1.0	0.0	Off|On		Switches extra low end on/off
P	0700003C	10	Bright	3	0.0	1.0	1.0	0.0	Off|On		Switches extra brightness on/off
E	0700003D	Glacian Drive	AMP	Drive	Glacian Drive is based on the drive channel of the famous Bogner® Shiva* combo (20th anniversary version). Our replica reproduces the glassy hi-fi driven sound powered by a pair of KT88 power tubes. This is a super wide-open sound with immerse headroom, sensitive moods, and great low end response.
P	0700003D	0	Gain	0	0.0	100.0	1.0	30.0			Controls the gain amount (pre gain)
P	0700003D	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	0700003D	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	0700003D	3	Bass	0	0.0	100.0	1.0	50.0			
P	0700003D	4	Middle	0	0.0	100.0	1.0	50.0			
P	0700003D	5	Treble	0	0.0	100.0	1.0	50.0			
E	0700003E	Tang A30 Drive	AMP	Drive	The Tang A30 Drive is based on the famous Orange® AD30* amp head (CH 2), a 30-watt, vintage modern Class A model with Orange®*'s famous "juicy" sound. Adjust the GAIN knob to get the
P	0700003E	0	Gain	0	0.0	100.0	1.0	30.0			Controls the gain amount (pre gain)
P	0700003E	1	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	0700003E	2	Bass	0	0.0	100.0	1.0	50.0			
P	0700003E	3	Middle	0	0.0	100.0	1.0	50.0			
P	0700003E	4	Treble	0	0.0	100.0	1.0	50.0			
E	07000042	Fryman B	AMP	Drive	Fryman B is based on a famous UK-style boutique amp head (BE channel). This is an incredible tone machine based on the classic hot British amps. But this amp
P	07000042	0	Gain	0	0.0	100.0	1.0	30.0			Controls the gain amount (pre gain)
P	07000042	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	07000042	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	07000042	3	Bass	0	0.0	100.0	1.0	50.0			
P	07000042	4	Middle	0	0.0	100.0	1.0	50.0			
P	07000042	5	Treble	0	0.0	100.0	1.0	50.0			
P	07000042	6	Voice	2	0.0	1.0	1.0	0.0	V1|V2		
P	07000042	7	Fat	3	0.0	1.0	1.0	0.0	Off|On		
P	07000042	8	C45	3	0.0	1.0	1.0	0.0	Off|On		
E	07000045	Boger XT Blue V	AMP	Drive	This model is based on the 2nd channel (the blue channel) of the famous Bogner ® Ecstasy* head (vintage sound character), which has been a favorite for every style and genre of music since 1992.
P	07000045	0	Gain	0	0.0	100.0	1.0	30.0			Controls the gain amount (pre gain)
P	07000045	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	07000045	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	07000045	3	Bass	0	0.0	100.0	1.0	50.0			
P	07000045	4	Middle	0	0.0	100.0	1.0	50.0			
P	07000045	5	Treble	0	0.0	100.0	1.0	50.0			
P	07000045	6	Bright	2	0.0	2.0	1.0	0.0	I|II|III		Controls the effect brightness
P	07000045	7	Plexi Mode	3	0.0	1.0	1.0	0.0	Off|On		Switches Plexi Mode on/off; in Plexi Mode the amp performs like a plexi- style amp
E	07000046	Boger XT Blue M	AMP	Drive	This model is based on the 2nd channel (the blue channel) of the famous Bogner ® Ecstasy* head (modern sound character), which has been a favorite for every style and genre of music since 1992.
P	07000046	0	Gain	0	0.0	100.0	1.0	30.0			Controls the gain amount (pre gain)
P	07000046	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	07000046	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	07000046	3	Bass	0	0.0	100.0	1.0	50.0			
P	07000046	4	Middle	0	0.0	100.0	1.0	50.0			
P	07000046	5	Treble	0	0.0	100.0	1.0	50.0			
P	07000046	6	Bright	2	0.0	2.0	1.0	0.0	I|II|III		Controls the effect brightness
P	07000046	7	Plexi Mode	3	0.0	1.0	1.0	0.0	Off|On		Switches Plexi Mode on/off; in Plexi Mode the amp performs like a plexi- style amp
E	07000047	Soloist 100 Crunch	AMP	Drive	This model is an amp simulator based on the sound characteristics of the legendary Soldano® SLO100* amp head (NORMAL channel, dirty sound), which set a benchmark for modern amps. The reason you find the sound so familiar is because you've been hearing it on gold records since 1987.
P	07000047	0	Gain	0	0.0	100.0	1.0	30.0			Controls the gain amount (pre gain)
P	07000047	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	07000047	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	07000047	3	Bass	0	0.0	100.0	1.0	50.0			
P	07000047	4	Middle	0	0.0	100.0	1.0	50.0			
P	07000047	5	Treble	0	0.0	100.0	1.0	50.0			
E	07000048	Emperor Drive	AMP	Drive	Meet the Emperor of Tone! Based on the Matchless™ Chieftain 212 combo* (driven sound), the Emperor features the rich harmonics and matchless sensitivity that made this amp a Class A legend.
P	07000048	0	Gain	0	0.0	100.0	1.0	30.0			Controls the gain amount (pre gain)
P	07000048	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	07000048	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	07000048	3	Bass	0	0.0	100.0	1.0	50.0			
P	07000048	4	Middle	0	0.0	100.0	1.0	50.0			
P	07000048	5	Treble	0	0.0	100.0	1.0	50.0			
E	07000049	Dr. 38 Drive	AMP	Drive	This model is based on one of Dr. Z®*'s
P	07000049	0	Gain	0	0.0	100.0	1.0	30.0			Controls the output volume (pre gain)
P	07000049	1	Tone Cut	0	0.0	100.0	1.0	50.0			Counterclockwise controls the effect tone
P	07000049	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	07000049	3	Bass	0	0.0	100.0	1.0	50.0			
P	07000049	4	Middle	0	0.0	100.0	1.0	50.0			
P	07000049	5	Treble	0	0.0	100.0	1.0	50.0			
E	0700004A	Superstar Drive	AMP	Drive	The Superstar Drive is based on the drive channel of the famous Mesa/Boogie® Lone Star®* combo, bringing you that well-balanced, smooth American-style drive with a rich combination of both vintage and modern tones.
P	0700004A	0	Input	0	0.0	100.0	1.0	30.0			Controls the input sensitivity
P	0700004A	1	Gain	0	0.0	100.0	1.0	30.0			Controls the gain amount
P	0700004A	2	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	0700004A	3	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	0700004A	4	Bass	0	0.0	100.0	1.0	50.0			
P	0700004A	5	Middle	0	0.0	100.0	1.0	50.0			
P	0700004A	6	Treble	0	0.0	100.0	1.0	50.0			
E	0700004B	Hot Kitty Drive	AMP	Drive	Based on the 2nd channel of the famous Bad Cat® Hot Cat 30* amp, the Hot Kitty Drive is a total Class A drive machine. The unique tone finds itself somewhere between British and USA territories with complex mids, tight lows and rich upper harmonics.
P	0700004B	0	Gain	0	0.0	100.0	1.0	30.0			Controls the gain amount
P	0700004B	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	0700004B	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	0700004B	3	Bass	0	0.0	100.0	1.0	50.0			
P	0700004B	4	Edge	0	0.0	100.0	1.0	50.0			Controls the high and high-mid tone character Dumbell ODS (Mono I/O) Here comes the THE LEGEND! The Dumbell ODS 2 is based on the legendary Dumble® Overdrive Special* amp head (Overdrive section on), providing THAT tone created by lots of legendary jazz/ blues/fusion musicians.
P	0700004B	5	Treble	0	0.0	100.0	1.0	50.0			
E	0700004C	Dumbell ODS 2	AMP	Drive	
P	0700004C	0	Input	0	0.0	100.0	1.0	50.0			
P	0700004C	1	Gain	0	0.0	100.0	1.0	30.0			
P	0700004C	2	Presence	0	0.0	100.0	1.0	50.0			
P	0700004C	3	Master	0	0.0	100.0	1.0	50.0			
P	0700004C	4	Bass	0	0.0	100.0	1.0	50.0			
P	0700004C	5	Middle	0	0.0	100.0	1.0	50.0			
P	0700004C	6	Treble	0	0.0	100.0	1.0	50.0			
P	0700004C	7	Bright	3	0.0	1.0	1.0	0.0	Off|On		
P	0700004C	8	Fat	3	0.0	1.0	1.0	0.0	Off|On		
P	0700004C	9	Deep	3	0.0	1.0	1.0	0.0	Off|On		
P	0700004C	10	Voice	2	0.0	1.0	1.0	0.0	Rock|Jazz		
E	0700004E	Marshell 900	AMP	Hi Gain	This model is an amp simulator based on the sound characteristics of the legendary Marshall® JCM900 (model 4100, CH B)* amp head. Released in 1990, it was designed to produce more gain, less noise and stainless Marshall® tone.
P	0700004E	0	Gain	0	0.0	100.0	1.0	50.0			Controls the gain amount (pre gain)
P	0700004E	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	0700004E	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	0700004E	3	Bass	0	0.0	100.0	1.0	50.0			
P	0700004E	4	Middle	0	0.0	100.0	1.0	50.0			
P	0700004E	5	Treble	0	0.0	100.0	1.0	50.0			
E	07000053	Tang R100	AMP	Hi Gain	The Tang R100 is based on the famous Orange® Rockerverb 100™* amp head, Orange®*'s first high gain amplifier. Its unique thick voice has become eternally linked with hard rock/stoner rock.
P	07000053	0	Gain	0	0.0	100.0	1.0	50.0			Controls the gain amount (pre gain)
P	07000053	1	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	07000053	2	Bass	0	0.0	100.0	1.0	50.0			
P	07000053	3	Middle	0	0.0	100.0	1.0	50.0			
P	07000053	4	Treble	0	0.0	100.0	1.0	50.0			
E	07000058	Messe IV Lead	AMP	Hi Gain	The classic Boogie Lead sound...and beyond. This model is based on the legendary Mesa/Boogie® Mark IV™* amp head (LEAD channel). This massive lead tone is one of the most beautifully voiced tones that can always be heard in a mix.
P	07000058	0	Gain	0	0.0	100.0	1.0	50.0			Controls the gain amount
P	07000058	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	07000058	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	07000058	3	Bass	0	0.0	100.0	1.0	50.0			
P	07000058	4	Middle	0	0.0	100.0	1.0	50.0			
P	07000058	5	Treble	0	0.0	100.0	1.0	50.0			
P	07000058	8	Fat	3	0.0	1.0	1.0	0.0	Off|On		Switch on to get a fatter sound
P	07000058	9	Bright	3	0.0	1.0	1.0	0.0	Off|On		Switches extra brightness on/off
P	07000058	10	Voicing	2	0.0	1.0	1.0	0.0	Mid Gain|Harmony		Selects from two voicings: Mid Gain (a punchier sound with more mids and distortion)/Harmony (a more balanced sound)
E	07000059	Soloist 100 Lead	AMP	Hi Gain	This model is an amp simulator based on the sound characteristics of the legendary Soldano® SLO100* amp head (OVERDRIVE channel), which set a benchmark for modern amps. The reason you find the sound so familiar is because you've been hearing it on gold records since 1987.
P	07000059	0	Gain	0	0.0	100.0	1.0	50.0			Controls the gain amount (pre gain)
P	07000059	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	07000059	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	07000059	3	Bass	0	0.0	100.0	1.0	50.0			
P	07000059	4	Middle	0	0.0	100.0	1.0	50.0			
P	07000059	5	Treble	0	0.0	100.0	1.0	50.0			
E	0700005A	Eddie 51	AMP	Hi Gain	The Eddie 51 is based on a heavy rock
P	0700005A	0	Gain	0	0.0	100.0	1.0	50.0			Controls the gain amount (pre gain)
P	0700005A	1	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	0700005A	2	Bass	0	0.0	100.0	1.0	50.0			
P	0700005A	3	Middle	0	0.0	100.0	1.0	50.0			
P	0700005A	4	Treble	0	0.0	100.0	1.0	50.0			
P	0700005A	6	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
E	0700005E	Fryman HB	AMP	Hi Gain	Fryman HB is based on a famous UK- style boutique amp head (HBE channel). This is an incredible tone machine based on the classic hot British amps. But this amp is extremely versatile: with some knob tweaking, you'll be amazed by the super tight low ends, sweet mids and rich harmonics.
P	0700005E	0	Gain	0	0.0	100.0	1.0	50.0			Controls the gain amount (pre gain)
P	0700005E	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	0700005E	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	0700005E	3	Bass	0	0.0	100.0	1.0	50.0			
P	0700005E	4	Middle	0	0.0	100.0	1.0	50.0			
P	0700005E	5	Treble	0	0.0	100.0	1.0	50.0			
P	0700005E	6	Voice	2	0.0	1.0	1.0	0.0	V1|V2		
P	0700005E	7	Fat	3	0.0	1.0	1.0	0.0	Off|On		
P	0700005E	8	C45	3	0.0	1.0	1.0	0.0	Off|On		
E	07000061	Engle Saga 1	AMP	Hi Gain	The Engle Saga 1 is based on the famous ENGL® Savage 120 E610* amp head (Channel 4, contour off). This replica reproduces the iconic modern German rock sound featuring fast response, enhanced headroom and punchy dynamics.
P	07000061	0	Input	0	0.0	100.0	1.0	50.0			Controls the input sensitivity
P	07000061	1	Gain	0	0.0	100.0	1.0	50.0			Controls the gain amount
P	07000061	2	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	07000061	3	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	07000061	4	Bass	0	0.0	100.0	1.0	50.0			
P	07000061	5	Middle	0	0.0	100.0	1.0	50.0			
P	07000061	6	Treble	0	0.0	100.0	1.0	50.0			
P	07000061	7	Voice	2	0.0	1.0	1.0	0.0	Rough|Smooth		Selects overall sound character from Rough to Smooth
P	07000061	8	Depth Boost	3	0.0	1.0	1.0	0.0	Off|On		Switches extra resonance on/ off
E	07000062	Engle Saga 2	AMP	Hi Gain	The Engle Saga 2 is based on the famous ENGL® Savage 120 E610* amp head (Channel 4, contour on). This replica reproduces the iconic modern German rock sound featuring fast response, enhanced headroom and punchy dynamics.
P	07000062	0	Input	0	0.0	100.0	1.0	50.0			Controls the input sensitivity
P	07000062	1	Gain	0	0.0	100.0	1.0	50.0			Controls the gain amount
P	07000062	2	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	07000062	3	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	07000062	4	Bass	0	0.0	100.0	1.0	50.0			
P	07000062	5	Middle	0	0.0	100.0	1.0	50.0			
P	07000062	6	Treble	0	0.0	100.0	1.0	50.0			
P	07000062	7	Voice	2	0.0	1.0	1.0	0.0	Rough|Smooth		Selects overall sound character from Rough to Smooth
P	07000062	8	Depth Boost	3	0.0	1.0	1.0	0.0	Off|On		Switches extra resonance on/ off
E	07000063	Powerengle Lead	AMP	Hi Gain	The Powerengle Lead is based on the lead channel (Channel 4) of the famous ENGL® Powerball II E645/2* amp head. Truly ideal for modern rock and metal, it features a tight low end, a huge amount of gain, sharp clarity, and great dynamics.
P	07000063	0	Gain	0	0.0	100.0	1.0	50.0			Controls the gain amount (pre gain)
P	07000063	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	07000063	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	07000063	3	Bass	0	0.0	100.0	1.0	50.0			
P	07000063	4	Middle	0	0.0	100.0	1.0	50.0			
P	07000063	5	Treble	0	0.0	100.0	1.0	50.0			
E	07000065	Dizzle VH B	AMP	Hi Gain	The Dizzle VH B is based on the 3rd channel of the famous Diezel® VH4* amp head. Born in 1994, the VH4 set an incredibly high benchmark for boutique multi-channel amps, quickly making it a stage and studio standard. B stands for "blue panel" version.
P	07000065	0	Gain	0	0.0	100.0	1.0	50.0			Controls the gain amount (pre gain)
P	07000065	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	07000065	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	07000065	3	Bass	0	0.0	100.0	1.0	50.0			
P	07000065	4	Middle	0	0.0	100.0	1.0	50.0			
P	07000065	5	Treble	0	0.0	100.0	1.0	50.0			
E	07000066	Dizzle VH S	AMP	Hi Gain	The Dizzle VH S is based on the 3rd channel of the famous Diezel® VH4* amp head. Born in 1994, the VH4 set an incredibly high benchmark for boutique multi-channel amps, quickly making it a stage and studio standard. S stands for "silver panel" version.
P	07000066	0	Gain	0	0.0	100.0	1.0	50.0			Controls the gain amount (pre gain)
P	07000066	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	07000066	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	07000066	3	Bass	0	0.0	100.0	1.0	50.0			
P	07000066	4	Middle	0	0.0	100.0	1.0	50.0			
P	07000066	5	Treble	0	0.0	100.0	1.0	50.0			
E	07000068	Rector Dual V	AMP	Hi Gain	The Rector Dual V is based on an enduring rock' n' roll icon: the legendary Mesa/Boogie® Dual Rectifier® amp head (CH3, vintage). Music industry genres and scenes have come and gone since its first release in early 1990's, but this amp's monolithic heavy sound continues to be the standard for modern heavy rock.
P	07000068	0	Gain	0	0.0	100.0	1.0	50.0			Controls the gain amount (pre gain)
P	07000068	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	07000068	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	07000068	3	Bass	0	0.0	100.0	1.0	50.0			
P	07000068	4	Middle	0	0.0	100.0	1.0	50.0			
P	07000068	5	Treble	0	0.0	100.0	1.0	50.0			
E	07000069	Rector Dual M	AMP	Hi Gain	The Rector Dual M is based on an enduring rock' n' roll icon: the legendary Mesa/Boogie® Dual Rectifier® amp head (CH3, modern). Music industry genres and scenes have come and gone since its first release in early 1990's, but this amp's monolithic heavy sound continues to be the standard for modern heavy rock.
P	07000069	0	Gain	0	0.0	100.0	1.0	50.0			Controls the gain amount (pre gain)
P	07000069	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	07000069	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	07000069	3	Bass	0	0.0	100.0	1.0	50.0			
P	07000069	4	Middle	0	0.0	100.0	1.0	50.0			
P	07000069	5	Treble	0	0.0	100.0	1.0	50.0			
E	0700006A	Dizzle VH+ B	AMP	Hi Gain	
P	0700006A	0	Gain	0	0.0	100.0	1.0	50.0			
P	0700006A	1	Presence	0	0.0	100.0	1.0	50.0			
P	0700006A	2	Master	0	0.0	100.0	1.0	50.0			
P	0700006A	3	Bass	0	0.0	100.0	1.0	50.0			
P	0700006A	4	Middle	0	0.0	100.0	1.0	50.0			
P	0700006A	5	Treble	0	0.0	100.0	1.0	50.0			
E	0700006B	Dizzle VH+ S	AMP	Hi Gain	
P	0700006B	0	Gain	0	0.0	100.0	1.0	50.0			
P	0700006B	1	Presence	0	0.0	100.0	1.0	50.0			
P	0700006B	2	Master	0	0.0	100.0	1.0	50.0			
P	0700006B	3	Bass	0	0.0	100.0	1.0	50.0			
P	0700006B	4	Middle	0	0.0	100.0	1.0	50.0			
P	0700006B	5	Treble	0	0.0	100.0	1.0	50.0			
E	0700006F	Boger XT Red V	AMP	Hi Gain	This model is based on the 3rd channel (the red channel) of the famous Bogner ® Ecstasy* head (vintage sound character), which has been a favorite for every style and genre of music since 1992.
P	0700006F	0	Gain	0	0.0	100.0	1.0	50.0			Controls the gain amount (pre gain)
P	0700006F	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	0700006F	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	0700006F	3	Bass	0	0.0	100.0	1.0	50.0			
P	0700006F	4	Middle	0	0.0	100.0	1.0	50.0			
P	0700006F	5	Treble	0	0.0	100.0	1.0	50.0			
P	0700006F	6	Bright	2	0.0	2.0	1.0	0.0	I|II|III		Controls the effect brightness
P	0700006F	7	Plexi Mode	3	0.0	1.0	1.0	0.0	Off|On		Switches Plexi Mode on/off; in Plexi Mode the amp performs like a plexi- style amp
E	07000070	Boger XT Red M	AMP	Hi Gain	This model is based on the 3rd channel (the red channel) of the famous Bogner ® Ecstasy* head (modern sound character), which has been a favorite for every style and genre of music since 1992.
P	07000070	0	Gain	0	0.0	100.0	1.0	50.0			Controls the gain amount (pre gain)
P	07000070	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	07000070	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	07000070	3	Bass	0	0.0	100.0	1.0	50.0			
P	07000070	4	Middle	0	0.0	100.0	1.0	50.0			
P	07000070	5	Treble	0	0.0	100.0	1.0	50.0			
P	07000070	6	Bright	2	0.0	2.0	1.0	0.0	I|II|III		Controls the effect brightness
P	07000070	7	Plexi Mode	3	0.0	1.0	1.0	0.0	Off|On		Switches Plexi Mode on/off; in Plexi Mode the amp performs like a plexi- style amp
E	07000073	Ampage Classic	AMP	Bass	The original rock bass sound. The Ampage Classic is based on the legendary Ampeg® SVT* bass amp head. Born in 1969, the rich sounding all- tube monster basically defined the bass sound of rock and roll from then on. We modified the Frequency switch with a modern Ampeg®* design for more tonal flexibility.
P	07000073	0	Gain	0	0.0	100.0	1.0	50.0			Controls the gain amount
P	07000073	1	Bass	0	0.0	100.0	1.0	50.0			
P	07000073	2	Middle	0	0.0	100.0	1.0	50.0			
P	07000073	3	Midrange	2	0.0	4.0	1.0	1.0	220Hz|450Hz|800Hz|1.6kHz|3kHz		Selects the center frequency
P	07000073	4	Treble	0	0.0	100.0	1.0	50.0			
P	07000073	5	Master	0	0.0	100.0	1.0	50.0			Controls the effect output
E	07000074	Ampage Flip	AMP	Bass	The legendary Flip Top is here! Our Ampage Flip is based on the legendary Ampeg® B-15* bass amp head. Originally designed by Jess Oliver, the easy-to- use amp produces incredible round, full-figured tone for which many have deemed it the holy grail of bass amps. Now it's finally within reach!
P	07000074	0	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
P	07000074	1	Bass	0	0.0	100.0	1.0	50.0			
P	07000074	2	Treble	0	0.0	100.0	1.0	50.0			
E	07000075	Voxy Bass	AMP	Bass	The British Invasion bass sound is now available. Voxy Bass is an amp simulator based on the sound characteristics of the legendary VOX®* AC-100* amp head, the amp that McCartney was using in 1965.
P	07000075	0	Volume	0	0.0	100.0	1.0	50.0			Controls the output volume (post gain)
P	07000075	1	Bass	0	0.0	100.0	1.0	50.0			
P	07000075	2	Treble	0	0.0	100.0	1.0	50.0			
E	07000076	Tang Bass	AMP	Bass	The Tang Bass is based on the famous Orange® AD200B* bass amp head, a straight forward amp with huge power. The four 6550 power tubes ensures a ground shaking tone with lots of dynamics.
P	07000076	0	Gain	0	0.0	100.0	1.0	50.0			Controls the effect output and gain amount
P	07000076	1	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	07000076	2	Bass	0	0.0	100.0	1.0	50.0			
P	07000076	3	Middle	0	0.0	100.0	1.0	50.0			
P	07000076	4	Treble	0	0.0	100.0	1.0	50.0			
E	07000077	Messe Bass 400	AMP	Bass	
P	07000077	0	Volume	0	0.0	100.0	1.0	50.0			
P	07000077	1	Master	0	0.0	100.0	1.0	50.0			
P	07000077	2	Bass	0	0.0	100.0	1.0	50.0			
P	07000077	3	Middle	0	0.0	100.0	1.0	50.0			
P	07000077	4	Treble	0	0.0	100.0	1.0	50.0			
E	07000078	Power Amp	AMP	Power Amp	This model is a tube power amp simulator with various tonal controls.
P	07000078	0	Tube Type	0	0.0	6.0	1.0	2.0			Selects from different power
P	07000078	1	Depth	0	0.0	100.0	1.0	50.0			Controls the effect depth
P	07000078	2	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	07000078	3	Sag	0	0.0	100.0	1.0	0.0			Turn up to reduce power supply voltage to create a compression feel
P	07000078	4	B+ Response	0	0.0	100.0	1.0	0.0			Controls the B+ voltage for a looser (turn up)/faster (turn down) picking response
P	07000078	5	Negative FB	0	0.0	100.0	1.0	50.0			Controls the negative feedback amount; turn up to get a quieter tone
P	07000078	6	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
E	0700007B	Pendragon Clean+	AMP	Clean	
P	0700007B	0	Gain	0	0.0	100.0	1.0	20.0			
P	0700007B	1	Volume	0	0.0	100.0	1.0	50.0			
P	0700007B	2	Bass	0	0.0	100.0	1.0	50.0			
P	0700007B	3	Middle	0	0.0	100.0	1.0	50.0			
P	0700007B	4	Treble	0	0.0	100.0	1.0	50.0			
E	0700007C	Pendragon Drive	AMP	Drive	The Pendragon Drive is based on the Boost channel of the famous Grindrod® Pendragon PG20C* combo, a masterpiece designed by tube amp guru Steve Grindrod, ex-chief designer of VOX®* & Marshall®*. Delivering you an authentic British tone that is warm and expressive, with some simple dialing you'll get in touch with the legendary UK rock'n'roll scenes. Turn up, stand back and you're ready to rock!
P	0700007C	0	Gain	0	0.0	100.0	1.0	30.0			Controls the gain amount (pre gain)
P	0700007C	1	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	0700007C	2	Bass	0	0.0	100.0	1.0	50.0			
P	0700007C	3	Middle	0	0.0	100.0	1.0	50.0			
P	0700007C	4	Treble	0	0.0	100.0	1.0	50.0			
E	0700007D	Dumbell ODS 1	AMP	Clean	
P	0700007D	0	Gain	0	0.0	100.0	1.0	30.0			
P	0700007D	1	Presence	0	0.0	100.0	1.0	50.0			
P	0700007D	2	Master	0	0.0	100.0	1.0	50.0			
P	0700007D	3	Bass	0	0.0	100.0	1.0	50.0			
P	0700007D	4	Middle	0	0.0	100.0	1.0	50.0			
P	0700007D	5	Treble	0	0.0	100.0	1.0	50.0			
P	0700007D	6	Bright	3	0.0	1.0	1.0	0.0	Off|On		
P	0700007D	7	Fat	3	0.0	1.0	1.0	0.0	Off|On		
P	0700007D	8	Deep	3	0.0	1.0	1.0	0.0	Off|On		
P	0700007D	9	Voice	2	0.0	1.0	1.0	0.0	Rock|Jazz		
E	0700007F	Brown Super	AMP	Clean	The Brown Super is an amp simulator based on the Fender® Brownface Super- Amp* (6G4 version), one of the first twin- speaker "professional" amp, delivering a touch sensitive, sweet Brownface-era tone.
P	0700007F	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	0700007F	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	0700007F	2	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0700007F	3	Bass	0	0.0	100.0	1.0	40.0			
P	0700007F	4	Treble	0	0.0	100.0	1.0	50.0			
E	07000083	Soloist 100 Clean HQ	PRE AMP	Clean	Hotone's next-gen effect algorithms! Leading a qualitative leap in both hearing and playing. This model is an amplifier simulator that uses our latest generation modeling technology to re-model the sound characteristics of the legendary Soldano® SLO100* amp head (NORMAL channel, clean sound) to achieve a more dynamic, detailed, high-quality sound.
P	07000083	0	Gain	0	0.0	100.0	1.0	20.0			Controls the gain amount
P	07000083	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	07000083	3	Bass	0	0.0	100.0	1.0	50.0			
P	07000083	4	Middle	0	0.0	100.0	1.0	50.0			
P	07000083	5	Treble	0	0.0	100.0	1.0	50.0			
P	07000083	6	Bright	3	0.0	1.0	1.0	1.0	Off|On		Switches extra brightness on/off
P	07000083	9	Preamp Tube	0	0.0	4.0	1.0	3.0			Selects from different preamp tube types
E	07000084	Soloist 100 Crunch HQ	PRE AMP	Drive	Hotone's next-gen effect algorithms! Leading a qualitative leap in both hearing and playing. This model is an amplifier simulator that uses our latest generation modeling technology to re-model the sound characteristics of the legendary Soldano® SLO100* amp head (NORMAL channel, dirty sound) to achieve a more dynamic, detailed, high-quality sound.
P	07000084	0	Gain	0	0.0	100.0	1.0	20.0			Controls the gain amount (pre gain)
P	07000084	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	07000084	3	Bass	0	0.0	100.0	1.0	50.0			
P	07000084	4	Middle	0	0.0	100.0	1.0	50.0			
P	07000084	5	Treble	0	0.0	100.0	1.0	50.0			
P	07000084	6	Bright	3	0.0	1.0	1.0	1.0	Off|On		Switches extra brightness on/off
P	07000084	9	Preamp Tube	0	0.0	4.0	1.0	3.0			Selects from different preamp tube types
E	07000085	Soloist 100 Lead HQ	PRE AMP	Hi Gain	Hotone's next-gen effect algorithms! Leading a qualitative leap in both hearing and playing. This model is an amplifier simulator that uses our latest generation modeling technology to re-model the sound characteristics of the legendary Soldano® SLO100* amp head (OVERDRIVE channel) to achieve a more dynamic, detailed, high-quality sound.
P	07000085	0	Gain	0	0.0	100.0	1.0	20.0			Controls the gain amount (pre gain)
P	07000085	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	07000085	3	Bass	0	0.0	100.0	1.0	50.0			
P	07000085	4	Middle	0	0.0	100.0	1.0	50.0			
P	07000085	5	Treble	0	0.0	100.0	1.0	50.0			
P	07000085	8	Preamp Tube	0	0.0	4.0	1.0	3.0			Selects from different preamp tube types
E	07000089	Petrus Clean HQ	PRE AMP	Clean	Hotone's next-gen effect algorithms! Leading a qualitative leap in both hearing and playing. This model recreates the sound characteristics of the famous Mesa/ Boogie® JP-2C™* amp (CH1), John Petrucci's signature amp head, delivering a crystal-like clean sound with tons of headroom.
P	07000089	0	Gain	0	0.0	100.0	1.0	20.0			Controls the gain amount (pre gain)
P	07000089	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	07000089	3	Bass	0	0.0	100.0	1.0	50.0			
P	07000089	4	Middle	0	0.0	100.0	1.0	50.0			
P	07000089	5	Treble	0	0.0	100.0	1.0	50.0			
P	07000089	8	Preamp Tube	0	0.0	4.0	1.0	3.0			Selects from different preamp tube types
E	0700008A	Petrus Crunch HQ	PRE AMP	Drive	Hotone's next-gen effect algorithms! Leading a qualitative leap in both hearing and playing. This model recreates the sound characteristics of the famous Mesa/ Boogie® JP-2C™* amp (CH2), John Petrucci's signature amp head, delivering a tight, agressive crunch tone.
P	0700008A	0	Gain	0	0.0	100.0	1.0	30.0			Controls the gain amount (pre gain)
P	0700008A	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	0700008A	3	Bass	0	0.0	100.0	1.0	50.0			
P	0700008A	4	Middle	0	0.0	100.0	1.0	50.0			
P	0700008A	5	Treble	0	0.0	100.0	1.0	50.0			
P	0700008A	6	Pull Gain	3	0.0	1.0	1.0	0.0	Off|On		Switches extra gain on/off
P	0700008A	8	Shred	3	0.0	1.0	1.0	1.0	Off|On		Switches extra upper harmonic on/ off
P	0700008A	16	Preamp Tube	0	0.0	4.0	1.0	3.0			Selects from different preamp tube types
E	0700008B	Petrus Lead HQ	PRE AMP	Hi Gain	Hotone's next-gen effect algorithms! Leading a qualitative leap in both hearing and playing. This model recreates the sound characteristics of the famous Mesa/ Boogie® JP-2C™* amp (CH3), John Petrucci's signature amp head, delivering a huge lead tone with clarity that suits for every shredder.
P	0700008B	0	Gain	0	0.0	100.0	1.0	50.0			Controls the gain amount (pre gain)
P	0700008B	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	0700008B	3	Bass	0	0.0	100.0	1.0	50.0			
P	0700008B	4	Middle	0	0.0	100.0	1.0	50.0			
P	0700008B	5	Treble	0	0.0	100.0	1.0	50.0			
P	0700008B	6	Pull Gain	3	0.0	1.0	1.0	0.0	Off|On		Switches extra gain on/off
P	0700008B	8	Shred	3	0.0	1.0	1.0	1.0	Off|On		Switches extra upper harmonic on/ off
P	0700008B	16	Preamp Tube	0	0.0	4.0	1.0	3.0			Selects from different preamp tube types
E	08000000	Tweed Chap	PRE AMP	Clean	The Tweed Chap is an amp simulator based on the sound characteristics of the legendary Fender® Tweed Champ* amp (5F1 version), an awesome little "practice amp" with huge tone. Crank it up you get the sweet "boxy" sound which made it popular in studios.
P	08000000	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	08000000	1	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
E	08000001	Tweed Lux	PRE AMP	Clean	The Tweed Lux is an amp simulator based on the sound characteristics of the legendary Fender® Tweed Deluxe* amp (5E3 version, BRIGHT channel). Featuring rich, singing clean and juicy, luscious overdrive, the mysterious DELUXE amp with the TWEED cover can be found everywhere from studios to bedrooms.
P	08000001	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	08000001	1	Tone	0	0.0	100.0	1.0	50.0			Controls the effect tone
P	08000001	2	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
E	08000002	Tweed Prince	PRE AMP	Clean	The Tweed Prince is an amp simulator based on one of the legendary studio
P	08000002	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	08000002	1	Tone	0	0.0	100.0	1.0	50.0			Controls the effect tone
P	08000002	2	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
E	08000003	Baseman Norm	PRE AMP	Clean	This model is an amp simulator based on the sound characteristics of the legendary Fender® Bassman®* amp (5F6-A version, Normal channel), the American legend with a twangy top and fat bottom end. Originally designed for bass, it soon became popular among guitar players.
P	08000003	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	08000003	1	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	08000003	2	Bass	0	0.0	100.0	1.0	30.0			
P	08000003	3	Middle	0	0.0	100.0	1.0	50.0			
P	08000003	4	Treble	0	0.0	100.0	1.0	50.0			
E	08000004	Black Twin	PRE AMP	Clean	The original clean sound. The Black Twin is based on the legendary Fender® '65 Twin Reverb®* amp. It provides a super clean, crystal-like sound with scooped mids, popularly known as the "Blackface Sound".
P	08000004	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	08000004	1	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	08000004	2	Bass	0	0.0	100.0	1.0	50.0			
P	08000004	3	Middle	0	0.0	100.0	1.0	40.0			
P	08000004	4	Treble	0	0.0	100.0	1.0	60.0			
P	08000004	5	Bright	3	0.0	1.0	1.0	1.0	Off|On		Switches extra brightness on/off
E	08000005	Black Deluxe	PRE AMP	Clean	The Black Deluxe is an amp simulator based on the legendary Fender® Blackface Deluxe Reverb®* amp (Normal CH), providing you a more scooped "blackface" sound with chime-y highs. Plus, it's easier to crank up too!
P	08000005	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	08000005	1	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	08000005	2	Bass	0	0.0	100.0	1.0	50.0			
P	08000005	3	Treble	0	0.0	100.0	1.0	50.0			
E	08000006	Black Deluxe+	PRE AMP	Clean	
P	08000006	0	Volume	0	0.0	100.0	1.0	20.0			
P	08000006	1	Output	0	0.0	100.0	1.0	50.0			
P	08000006	2	Bass	0	0.0	100.0	1.0	50.0			
P	08000006	3	Treble	0	0.0	100.0	1.0	50.0			
E	08000007	Black Prince	PRE AMP	Clean	The Black Prince is an amp simulator based on the Fender® Blackface Princeton®* amp (AA964 version). Push it to the verge of breakup you'll find the fantastic tone beloved by lots of musicians.
P	08000007	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	08000007	1	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	08000007	2	Bass	0	0.0	100.0	1.0	50.0			
P	08000007	3	Treble	0	0.0	100.0	1.0	50.0			
E	08000008	Black Super	PRE AMP	Clean	The Black Super is an amp simulator based on the Fender® Blackface Super Reverb®* amp (AB763 version), a huge sounding amp delivering you the lovely "blackface" chimes with enhanced treble and bass.
P	08000008	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	08000008	1	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	08000008	2	Bass	0	0.0	100.0	1.0	50.0			
P	08000008	3	Middle	0	0.0	100.0	1.0	40.0			
P	08000008	4	Treble	0	0.0	100.0	1.0	50.0			
P	08000008	5	Bright	3	0.0	1.0	1.0	1.0	Off|On		Switches extra brightness on/off
E	08000009	Black Vibra	PRE AMP	Clean	The Black Vibra is an amp simulator based on the Fender® Blackface Vibroverb®* amp (AA763 version), which contributed a lot on SRV's iconic colossal tone. Plug in a classic ST-type guitar and you'll feel your Texas blood flooding!
P	08000009	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	08000009	1	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	08000009	2	Bass	0	0.0	100.0	1.0	50.0			
P	08000009	3	Treble	0	0.0	100.0	1.0	50.0			
P	08000009	4	Bright	3	0.0	1.0	1.0	1.0	Off|On		Switches extra brightness on/off
E	0800000A	Brown King Clean	PRE AMP	Clean	The Brown King Clean is an amp simulator based on the Fender® Brownface Vibro-King®* amp (FAT switch off), one of Gary Clark Jr.'s favorite. It gives you a beautiful shimmering clean when turned down, and a serious touch- sensitive dirt when cranked up.
P	0800000A	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	0800000A	1	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0800000A	2	Bass	0	0.0	100.0	1.0	50.0			
P	0800000A	3	Middle	0	0.0	100.0	1.0	40.0			
P	0800000A	4	Treble	0	0.0	100.0	1.0	50.0			
E	0800000B	Brown Vibra	PRE AMP	Clean	The Brown Vibra is an amp simulator based on the Fender® Brownface Vibrolux®* Amp (6G11 version), giving you a warmer, slightly dirtier Fender®* tone. It became a rock legend after Mark Knopfler used it to record the famous Sultan of the Swing album.
P	0800000B	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	0800000B	1	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0800000B	2	Bass	0	0.0	100.0	1.0	50.0			
P	0800000B	3	Treble	0	0.0	100.0	1.0	50.0			
E	0800000C	Brown Concert	PRE AMP	Clean	The Brown Concert is an amp simulator based on the Fender® Brownface Concert®* Amp (6G12 version, Vibrato input), one of the crown jewels of vintage amps. The sound is pure, shimmering with lots of headroom. Of course you can also push it to the edge to get a mild, brown-ish overdrive.
P	0800000C	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	0800000C	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	0800000C	2	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0800000C	3	Bass	0	0.0	100.0	1.0	50.0			
P	0800000C	4	Treble	0	0.0	100.0	1.0	50.0			
E	0800000D	Silver Twin	PRE AMP	Clean	The Silver Twin is based on a 1970's Fender® Silverface Twin Reverb®* amp (AC568 circuit, Vibrato input), giving you a different sculpting of the classic "Fender®* Tone" – a crystal-like sound with scooped mids and great headroom.
P	0800000D	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	0800000D	1	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0800000D	2	Bass	0	0.0	100.0	1.0	50.0			
P	0800000D	3	Middle	0	0.0	100.0	1.0	50.0			
P	0800000D	4	Treble	0	0.0	100.0	1.0	50.0			
E	0800000E	Silver Master	PRE AMP	Clean	The Silver Master is based on the legendary Fender® Silverface Bandmaster®* amp (early AB763 version), which was treated as the "holy grail of Fender®* tone". Not much tweaking is needed - Just plug in, turn up the volume and feel the magic.
P	0800000E	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	0800000E	1	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0800000E	2	Bass	0	0.0	100.0	1.0	50.0			
P	0800000E	3	Treble	0	0.0	100.0	1.0	50.0			
P	0800000E	4	Bright	3	0.0	1.0	1.0	1.0	Off|On		Switches extra brightness on/off
E	0800000F	Superb Dual Clean	PRE AMP	Clean	SUPERB retro tone. The Superb Dual Clean is based on the famous Supro® Dual-Tone 1624T* combo (CH 1). It produces the sweet 60s "stairway" scene replica, from bell-like cleans to gritty blues.
P	0800000F	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	0800000F	1	Tone	0	0.0	100.0	1.0	50.0			Controls the effect tone
P	0800000F	2	Output	0	0.0	100.0	1.0	50.0			Controls the master output
E	08000010	Voxy 15 TB	PRE AMP	Clean	This model is an amp simulator based on the sound characteristics of a vintage VOX®* AC15* combo (with Top Boost), the little brother of the legendary VOX® AC30*, giving you the same British Invasion sound.
P	08000010	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	08000010	1	Master	0	0.0	100.0	1.0	50.0			Controls the effect output
P	08000010	2	Bass	0	0.0	100.0	1.0	50.0			
P	08000010	3	Treble	0	0.0	100.0	1.0	50.0			
E	08000011	Voxy 30HW Norm	PRE AMP	Clean	This model is an amp simulator based on the sound characteristics of the VOX®* AC30HW* combo (Normal channel). As the UK music scene grew out of small pubs to later cross the Pond, almost everyone was using the combo amp covered with a diamond grill cloth, the legendary VOX® AC30*. This became the British Invasion sound.
P	08000011	0	Volume	0	0.0	100.0	1.0	20.0			Controls the output volume (post gain)
P	08000011	1	Master	0	0.0	100.0	1.0	50.0			Controls the effect output
P	08000011	2	Bright	3	0.0	1.0	1.0	0.0	Off|On		Switches extra brightness on/off
E	08000012	Hiway 103 Norm	PRE AMP	Clean	This model is an amp simulator based on the sound characteristics of the legendary Hiwatt® DR103* amp head (NORMAL channel), which has proved itself through decades of rock history (think Gilmour, Townshend, et al.). Set it up for pure, powerful, transparent tone or crank it to get some rich British overdrive – you decide!
P	08000012	0	Volume	0	0.0	100.0	1.0	30.0			Controls the effect output and gain amount
P	08000012	1	Master	0	0.0	100.0	1.0	50.0			Controls the effect output
P	08000012	2	Bass	0	0.0	100.0	1.0	50.0			
P	08000012	3	Middle	0	0.0	100.0	1.0	50.0			
P	08000012	4	Treble	0	0.0	100.0	1.0	50.0			
E	08000013	Watchman	PRE AMP	Clean	This is an amp simulator based on the Gibson® Scout* amp, a rare vintage amp with a smooth vintage clean sound.
P	08000013	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	08000013	1	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
E	08000014	Jazz Clean	PRE AMP	Clean	The legendary Solid sound. Our Jazz Clean is based on the immaculate "JC clean" 2x12 solid-state jazz-amp combo. The pure transparent clean sound has ruled for more than four decades and remains incontestably reliable among pro musicians.
P	08000014	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output
P	08000014	1	Bass	0	0.0	100.0	1.0	50.0			
P	08000014	2	Middle	0	0.0	100.0	1.0	50.0			
P	08000014	3	Treble	0	0.0	100.0	1.0	50.0			
P	08000014	4	Bright	3	0.0	1.0	1.0	0.0	Off|On		Switches extra presence on/off
E	08000015	Emperor Clean	PRE AMP	Clean	Meet the Emperor of Tone! Based on the Matchless™ Chieftain 212 combo* (clean sound), the Emperor features the rich harmonics and matchless sensitivity that made this amp a Class A legend.
P	08000015	0	Gain	0	0.0	100.0	1.0	20.0			Controls the gain amount (pre gain)
P	08000015	1	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	08000015	2	Bass	0	0.0	100.0	1.0	50.0			
P	08000015	3	Middle	0	0.0	100.0	1.0	50.0			
P	08000015	4	Treble	0	0.0	100.0	1.0	50.0			
E	08000016	Match 30 Clean	PRE AMP	Clean	Match 30 Clean is based on the unbeatable Matchless" DC-30 combo* - one of the earliest boutique amps, which takes the legendary UK-style Class A sound to a new level.
P	08000016	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	08000016	1	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	08000016	2	Bass	0	0.0	100.0	1.0	50.0			
P	08000016	3	Treble	0	0.0	100.0	1.0	50.0			
E	08000017	Tang A30 Clean	PRE AMP	Clean	The Tangerine A30 Clean is based on the famous Orange® AD30* amp head (CH 1), a 30-watt, vintage modern Class A model with Orange®*'s famous "juicy" sound. Adjust the GAIN knob to get the
P	08000017	0	Gain	0	0.0	100.0	1.0	20.0			Controls the gain amount (pre gain)
P	08000017	1	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	08000017	2	Bass	0	0.0	100.0	1.0	50.0			
P	08000017	3	Middle	0	0.0	100.0	1.0	50.0			
P	08000017	4	Treble	0	0.0	100.0	1.0	50.0			
E	08000019	Superstar Clean	PRE AMP	Clean	The Superstar Clean is based on the clean channel of the famous Mesa/ Boogie® Lone Star®* combo, bringing you a punchy, shimmering twang with love and joy.
P	08000019	0	Gain	0	0.0	100.0	1.0	30.0			Controls the gain amount (pre gain)
P	08000019	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	08000019	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	08000019	3	Bass	0	0.0	100.0	1.0	50.0			
P	08000019	4	Middle	0	0.0	100.0	1.0	50.0			
P	08000019	5	Treble	0	0.0	100.0	1.0	50.0			
E	0800001A	Glacian Clean	PRE AMP	Clean	Glacian Clean is based on the clean channel of the famous Bogner® Shiva* combo (20th anniversary version). Our replica reproduces the glassy hi-fi clean sound powered by a pair of KT88 power tubes. This is a super wide-open sound with immerse headroom, sensitive moods, and great low end response.
P	0800001A	0	Gain	0	0.0	100.0	1.0	20.0			Controls the gain amount (pre gain)
P	0800001A	1	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	0800001A	2	Bass	0	0.0	100.0	1.0	50.0			
P	0800001A	3	Treble	0	0.0	100.0	1.0	50.0			
P	0800001A	4	Bright	3	0.0	1.0	1.0	0.0	Off|On		Switches extra brightness on/off
E	0800001B	Dr. 38 Clean	PRE AMP	Clean	This model is based on one of Dr. Z®*'s
P	0800001B	0	Gain	0	0.0	100.0	1.0	20.0			Controls the output volume (pre gain)
P	0800001B	1	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	0800001B	2	Bass	0	0.0	100.0	1.0	50.0			
P	0800001B	3	Middle	0	0.0	100.0	1.0	50.0			
P	0800001B	4	Treble	0	0.0	100.0	1.0	50.0			
E	0800001C	Dr. 66	PRE AMP	Clean	This model is based on a famous Dr. Z®* model: the simple-but-powerful Dr. Z® Route 66* amp. Thanks to a pair of KT66 power tubes in the power amp, this amp can bring you an adorable creamy thick sound with lots of dynamics and definition.
P	0800001C	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	0800001C	1	Output	0	0.0	100.0	1.0	50.0			Controls the master output
P	0800001C	2	Bass	0	0.0	100.0	1.0	50.0			
P	0800001C	3	Treble	0	0.0	100.0	1.0	50.0			
E	0800001F	Pendragon Clean	PRE AMP	Clean	The Pendragon Clean is based on the Normal channel of the famous Grindrod® Pendragon PG20C* combo (bright off), a masterpiece designed by tube amp guru Steve Grindrod, ex-chief designer of VOX®* & Marshall®*. Delivering you an authentic British tone that is warm and expressive, with some simple dialing you'll get in touch with the legendary UK rock'n'roll scenes. Turn up, stand back and you're ready to rock!
P	0800001F	0	Gain	0	0.0	100.0	1.0	20.0			Controls the gain amount (pre gain)
P	0800001F	1	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	0800001F	2	Bass	0	0.0	100.0	1.0	50.0			
P	0800001F	3	Middle	0	0.0	100.0	1.0	50.0			
P	0800001F	4	Treble	0	0.0	100.0	1.0	50.0			
E	08000020	Press Wrecker	PRE AMP	Clean	The Press Wrecker is based on the legendary Trainwreck® Express* amp, a super-rare boutique amp created by Ken Fischer, brings you a high end Plexi-style sound that reacts extremely faithful to your fingers.
P	08000020	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	08000020	1	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	08000020	2	Bass	0	0.0	100.0	1.0	50.0			
P	08000020	3	Middle	0	0.0	100.0	1.0	50.0			
P	08000020	4	Treble	0	0.0	100.0	1.0	50.0			
P	08000020	5	Bright	3	0.0	1.0	1.0	0.0	Off|On		Switches extra brightness on/off
E	08000021	Pool Wrecker	PRE AMP	Clean	The Pool Wrecker is based on the legendary Trainwreck® Liverpool* amp, a super-rare boutique amp created by Ken Fischer that reacts extremely faithful to your fingers. It creates a sound that mixes Plexi-style crunch with some Class-A chimes.
P	08000021	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	08000021	1	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	08000021	2	Bass	0	0.0	100.0	1.0	50.0			
P	08000021	3	Middle	0	0.0	100.0	1.0	50.0			
P	08000021	4	Treble	0	0.0	100.0	1.0	50.0			
P	08000021	5	Bright	3	0.0	1.0	1.0	0.0	Off|On		Switches extra brightness on/off
E	08000022	Hot Kitty Clean	PRE AMP	Clean	Based on the 1st channel of the famous Bad Cat® Hot Cat 30* amp, the Hot Kitty Clean is a total Class A clean machine. The unique tone finds itself somewhere between British and USA territories with rich upper harmonics.
P	08000022	0	Gain	0	0.0	100.0	1.0	20.0			Controls the gain amount (pre gain)
P	08000022	1	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
E	08000023	Soloist 100 Clean	PRE AMP	Clean	This model is an amp simulator based on the sound characteristics of the legendary Soldano® SLO100* amp head (NORMAL channel, clean sound), which set a benchmark for modern amps. The reason you find the sound so familiar is because you've been hearing it on gold records since 1987.
P	08000023	0	Gain	0	0.0	100.0	1.0	20.0			Controls the gain amount (pre gain)
P	08000023	1	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	08000023	2	Bass	0	0.0	100.0	1.0	50.0			
P	08000023	3	Middle	0	0.0	100.0	1.0	50.0			
P	08000023	4	Treble	0	0.0	100.0	1.0	50.0			
E	08000024	Baseman Bright	PRE AMP	Drive	This model is an amp simulator based on the sound characteristics of the legendary Fender® Bassman®* amp (5F6-A version, Bright channel), the American legend with a twangy top and fat bottom end. Originally designed for bass, it soon became popular among guitar players.
P	08000024	0	Volume	0	0.0	100.0	1.0	30.0			Controls the effect output and gain amount
P	08000024	1	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	08000024	2	Bass	0	0.0	100.0	1.0	50.0			
P	08000024	3	Middle	0	0.0	100.0	1.0	50.0			
P	08000024	4	Treble	0	0.0	100.0	1.0	50.0			
E	08000026	Brown King Drive	PRE AMP	Drive	The Brown King Drive is an amp simulator based on the Fender® Brownface Vibro- King®* amp (FAT switch on), one of Gary Clark Jr.'s favorite. It gives you a beautiful shimmering clean when turned down, and a serious touch-sensitive dirt when cranked up.
P	08000026	0	Volume	0	0.0	100.0	1.0	30.0			Controls the effect output and gain amount
P	08000026	1	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	08000026	2	Bass	0	0.0	100.0	1.0	50.0			
P	08000026	3	Middle	0	0.0	100.0	1.0	50.0			
P	08000026	4	Treble	0	0.0	100.0	1.0	50.0			
E	08000027	Voxy 30HW TB	PRE AMP	Drive	This model is an amp simulator based on the sound characteristics of the VOX®* AC30HW* combo (Top Boost channel). As the UK music scene grew out of small pubs to later cross the Pond, almost everyone was using the combo amp covered with a diamond grill cloth, the legendary VOX® AC-30*. This became the British Invasion sound.
P	08000027	0	Volume	0	0.0	100.0	1.0	30.0			Controls the effect output and gain amount
P	08000027	1	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	08000027	2	Bass	0	0.0	100.0	1.0	50.0			
P	08000027	3	Treble	0	0.0	100.0	1.0	50.0			
P	08000027	4	Char	2	0.0	1.0	1.0	0.0	Cool|Hot		Selects from two sound characters: Cool (lower gain)/Hot (higher gain)
E	08000028	Superb Dual Drive	PRE AMP	Drive	SUPERB retro tone.
P	08000028	0	Volume 1	0	0.0	100.0	1.0	50.0			
P	08000028	1	Tone 1	0	0.0	100.0	1.0	50.0			
P	08000028	2	Volume 2	0	0.0	100.0	1.0	50.0			
P	08000028	3	Tone 2	0	0.0	100.0	1.0	50.0			
P	08000028	4	Output	0	0.0	100.0	1.0	50.0			Controls the master output
E	08000029	Marshell Blues	PRE AMP	Drive	This model is an amp simulator based on the sound characteristics of the legendary Marshall® 1958* combo nicknamed "18 Watter" or "Mini Bluesbreaker®*" amp, a serious blues engine with incredible smooth, fat sound and great dynamics. A must-have in your armory!
P	08000029	0	Volume	0	0.0	100.0	1.0	30.0			Controls the effect output and gain amount
P	08000029	1	Tone	0	0.0	100.0	1.0	50.0			Controls the effect tone
P	08000029	2	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
E	0800002A	Marshell 45	PRE AMP	Drive	This Marshell 45 is an amp simulator based on the sound characteristics of the legendary Marshall® JTM 45* amp head (NORMAL channel). Born in 1962, it soon became popular among countless stars and quickly defined the '60s rock & blues sound.
P	0800002A	0	Volume	0	0.0	100.0	1.0	30.0			Controls the effect output and gain amount
P	0800002A	1	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0800002A	2	Bass	0	0.0	100.0	1.0	50.0			
P	0800002A	3	Middle	0	0.0	100.0	1.0	50.0			
P	0800002A	4	Treble	0	0.0	100.0	1.0	50.0			
E	0800002B	Marshell 45+	PRE AMP	Drive	
P	0800002B	0	Volume	0	0.0	100.0	1.0	30.0			
P	0800002B	1	Output	0	0.0	100.0	1.0	50.0			
P	0800002B	2	Bass	0	0.0	100.0	1.0	50.0			
P	0800002B	3	Middle	0	0.0	100.0	1.0	50.0			
P	0800002B	4	Treble	0	0.0	100.0	1.0	50.0			
E	0800002C	Marshell 45 Jump	PRE AMP	Drive	This Marshell 45 Jump is an amp simulator based on the sound characteristics of the legendary Marshall® JTM 45* amp head with "Jump" connection. Born in 1962, it soon became popular among countless stars and quickly defined the '60s rock & blues sound.
P	0800002C	0	Volume 1	0	0.0	100.0	1.0	30.0			
P	0800002C	1	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0800002C	2	Bass	0	0.0	100.0	1.0	50.0			
P	0800002C	3	Middle	0	0.0	100.0	1.0	50.0			
P	0800002C	4	Treble	0	0.0	100.0	1.0	50.0			
P	0800002C	5	Volume 2	0	0.0	100.0	1.0	50.0			
E	0800002D	Marshell 50	PRE AMP	Drive	This is an amp simulator based on the sound characteristics of the legendary Marshall® JMP 50* amp head (NORMAL channel). No explanation necessary — The tone is as legendary as the music it helped to create.
P	0800002D	0	Volume	0	0.0	100.0	1.0	30.0			Controls the effect output and gain amount
P	0800002D	1	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0800002D	2	Bass	0	0.0	100.0	1.0	50.0			
P	0800002D	3	Middle	0	0.0	100.0	1.0	50.0			
P	0800002D	4	Treble	0	0.0	100.0	1.0	50.0			
E	0800002E	Marshell 50+	PRE AMP	Drive	
P	0800002E	0	Volume	0	0.0	100.0	1.0	30.0			
P	0800002E	1	Output	0	0.0	100.0	1.0	50.0			
P	0800002E	2	Bass	0	0.0	100.0	1.0	50.0			
P	0800002E	3	Middle	0	0.0	100.0	1.0	50.0			
P	0800002E	4	Treble	0	0.0	100.0	1.0	50.0			
E	0800002F	Marshell 50 Jump	PRE AMP	Drive	This is an amp simulator based on the sound characteristics of the legendary Marshall® JMP 50* amp head with "Jump" connection. No explanation necessary — The tone is as legendary as the music it helped to create.
P	0800002F	0	Volume 1	0	0.0	100.0	1.0	30.0			
P	0800002F	1	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0800002F	2	Bass	0	0.0	100.0	1.0	50.0			
P	0800002F	3	Middle	0	0.0	100.0	1.0	50.0			
P	0800002F	4	Treble	0	0.0	100.0	1.0	50.0			
P	0800002F	5	Volume 2	0	0.0	100.0	1.0	50.0			
E	08000030	Marshell SLP	PRE AMP	Drive	Marshell SLP is an amp simulator based on the sound characteristics of the legendary Marshall® Super Lead 1959* amp head (Normal channel). No explanation necessary — The tone is as legendary as the music it helped to create. Since it has an extreme output (demanded by Pete Townshend!), we added a Output knob so you can take control.
P	08000030	0	Volume	0	0.0	100.0	1.0	30.0			Controls the effect output and gain amount
P	08000030	1	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	08000030	2	Bass	0	0.0	100.0	1.0	50.0			
P	08000030	3	Middle	0	0.0	100.0	1.0	50.0			
P	08000030	4	Treble	0	0.0	100.0	1.0	50.0			
E	08000031	Marshell SLP+	PRE AMP	Drive	
P	08000031	0	Volume	0	0.0	100.0	1.0	30.0			
P	08000031	1	Output	0	0.0	100.0	1.0	50.0			
P	08000031	2	Bass	0	0.0	100.0	1.0	50.0			
P	08000031	3	Middle	0	0.0	100.0	1.0	50.0			
P	08000031	4	Treble	0	0.0	100.0	1.0	50.0			
E	08000032	Marshell SLP Jump	PRE AMP	Drive	Marshell SLP Jump is an amp simulator based on the sound characteristics of the legendary Marshall® Super Lead 1959* amp head with "Jump" connection. No explanation necessary — The tone is as legendary as the music it helped to create. Since it has an extreme output (demanded by Pete Townshend!), we added a Output knob so you can take control.
P	08000032	0	Volume 1	0	0.0	100.0	1.0	30.0			
P	08000032	1	Volume 2	0	0.0	100.0	1.0	50.0			
P	08000032	2	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	08000032	3	Bass	0	0.0	100.0	1.0	50.0			
P	08000032	4	Middle	0	0.0	100.0	1.0	50.0			
P	08000032	5	Treble	0	0.0	100.0	1.0	50.0			
E	08000035	Marshell 800	PRE AMP	Drive	This model is an amp simulator based on the sound characteristics of the legendary Marshall® JCM800* amp head. Just think about the golden 1980's – a decade of heavy metal and THAT iconic, aggressive, crunchy BRITISH LEAD sound. Now the legend is back!
P	08000035	0	Gain	0	0.0	100.0	1.0	30.0			Controls the gain amount (pre gain)
P	08000035	1	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	08000035	2	Bass	0	0.0	100.0	1.0	50.0			
P	08000035	3	Middle	0	0.0	100.0	1.0	50.0			
P	08000035	4	Treble	0	0.0	100.0	1.0	50.0			
E	0800003C	Messe IIC+	PRE AMP	Drive	The California Dream. This model is based on the legendary Mesa/Boogie® Mark II C+™* amp head (LEAD channel). Now you have one of
P	0800003C	0	Gain	0	0.0	100.0	1.0	30.0			Controls the gain amount
P	0800003C	1	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	0800003C	2	Bass	0	0.0	100.0	1.0	50.0			
P	0800003C	3	Middle	0	0.0	100.0	1.0	50.0			
P	0800003C	4	Treble	0	0.0	100.0	1.0	50.0			
P	0800003C	6	Bass Shift	3	0.0	1.0	1.0	0.0	Off|On		
P	0800003C	7	Treble Shift	3	0.0	1.0	1.0	0.0	Off|On		
P	0800003C	8	Deep	3	0.0	1.0	1.0	0.0	Off|On		Switches extra low end on/off
P	0800003C	9	Bright	3	0.0	1.0	1.0	0.0	Off|On		Switches extra brightness on/off
E	0800003D	Glacian Drive	PRE AMP	Drive	Glacian Drive is based on the drive channel of the famous Bogner® Shiva* combo (20th anniversary version). Our replica reproduces the glassy hi-fi driven sound powered by a pair of KT88 power tubes. This is a super wide-open sound with immerse headroom, sensitive moods, and great low end response.
P	0800003D	0	Gain	0	0.0	100.0	1.0	30.0			Controls the gain amount (pre gain)
P	0800003D	1	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	0800003D	2	Bass	0	0.0	100.0	1.0	50.0			
P	0800003D	3	Middle	0	0.0	100.0	1.0	50.0			
P	0800003D	4	Treble	0	0.0	100.0	1.0	50.0			
E	0800003E	Tang A30 Drive	PRE AMP	Drive	The Tang A30 Drive is based on the famous Orange® AD30* amp head (CH 2), a 30-watt, vintage modern Class A model with Orange®*'s famous "juicy" sound. Adjust the GAIN knob to get the
P	0800003E	0	Gain	0	0.0	100.0	1.0	30.0			Controls the gain amount (pre gain)
P	0800003E	1	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	0800003E	2	Bass	0	0.0	100.0	1.0	50.0			
P	0800003E	3	Middle	0	0.0	100.0	1.0	50.0			
P	0800003E	4	Treble	0	0.0	100.0	1.0	50.0			
E	08000042	Fryman B	PRE AMP	Drive	Fryman B is based on a famous UK-style boutique amp head (BE channel). This is an incredible tone machine based on the classic hot British amps. But this amp
P	08000042	0	Gain	0	0.0	100.0	1.0	30.0			Controls the gain amount (pre gain)
P	08000042	1	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	08000042	2	Bass	0	0.0	100.0	1.0	50.0			
P	08000042	3	Middle	0	0.0	100.0	1.0	50.0			
P	08000042	4	Treble	0	0.0	100.0	1.0	50.0			
P	08000042	5	Voice	2	0.0	1.0	1.0	0.0	V1|V2		
P	08000042	6	Fat	3	0.0	1.0	1.0	0.0	Off|On		
P	08000042	7	C45	3	0.0	1.0	1.0	0.0	Off|On		
E	08000045	Boger XT Blue V	PRE AMP	Drive	This model is based on the 2nd channel (the blue channel) of the famous Bogner ® Ecstasy* head (vintage sound character), which has been a favorite for every style and genre of music since 1992.
P	08000045	0	Gain	0	0.0	100.0	1.0	30.0			Controls the gain amount (pre gain)
P	08000045	1	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	08000045	2	Bass	0	0.0	100.0	1.0	50.0			
P	08000045	3	Middle	0	0.0	100.0	1.0	50.0			
P	08000045	4	Treble	0	0.0	100.0	1.0	50.0			
P	08000045	5	Bright	2	0.0	2.0	1.0	0.0	I|II|III		Controls the effect brightness
P	08000045	6	Plexi Mode	3	0.0	1.0	1.0	0.0	Off|On		Switches Plexi Mode on/off; in Plexi Mode the amp performs like a plexi- style amp
E	08000046	Boger XT Blue M	PRE AMP	Drive	This model is based on the 2nd channel (the blue channel) of the famous Bogner ® Ecstasy* head (modern sound character), which has been a favorite for every style and genre of music since 1992.
P	08000046	0	Gain	0	0.0	100.0	1.0	30.0			Controls the gain amount (pre gain)
P	08000046	1	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	08000046	2	Bass	0	0.0	100.0	1.0	50.0			
P	08000046	3	Middle	0	0.0	100.0	1.0	50.0			
P	08000046	4	Treble	0	0.0	100.0	1.0	50.0			
P	08000046	5	Bright	2	0.0	2.0	1.0	0.0	I|II|III		Controls the effect brightness
P	08000046	6	Plexi Mode	3	0.0	1.0	1.0	0.0	Off|On		Switches Plexi Mode on/off; in Plexi Mode the amp performs like a plexi- style amp
E	08000047	Soloist 100 Crunch	PRE AMP	Drive	This model is an amp simulator based on the sound characteristics of the legendary Soldano® SLO100* amp head (NORMAL channel, dirty sound), which set a benchmark for modern amps. The reason you find the sound so familiar is because you've been hearing it on gold records since 1987.
P	08000047	0	Gain	0	0.0	100.0	1.0	30.0			Controls the gain amount (pre gain)
P	08000047	1	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	08000047	2	Bass	0	0.0	100.0	1.0	50.0			
P	08000047	3	Middle	0	0.0	100.0	1.0	50.0			
P	08000047	4	Treble	0	0.0	100.0	1.0	50.0			
E	08000048	Emperor Drive	PRE AMP	Drive	Meet the Emperor of Tone! Based on the Matchless™ Chieftain 212 combo* (driven sound), the Emperor features the rich harmonics and matchless sensitivity that made this amp a Class A legend.
P	08000048	0	Gain	0	0.0	100.0	1.0	30.0			Controls the gain amount (pre gain)
P	08000048	1	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	08000048	2	Bass	0	0.0	100.0	1.0	50.0			
P	08000048	3	Middle	0	0.0	100.0	1.0	50.0			
P	08000048	4	Treble	0	0.0	100.0	1.0	50.0			
E	08000049	Dr. 38 Drive	PRE AMP	Drive	This model is based on one of Dr. Z®*'s
P	08000049	0	Gain	0	0.0	100.0	1.0	30.0			Controls the output volume (pre gain)
P	08000049	1	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	08000049	2	Bass	0	0.0	100.0	1.0	50.0			
P	08000049	3	Middle	0	0.0	100.0	1.0	50.0			
P	08000049	4	Treble	0	0.0	100.0	1.0	50.0			
E	0800004A	Superstar Drive	PRE AMP	Drive	The Superstar Drive is based on the drive channel of the famous Mesa/Boogie® Lone Star®* combo, bringing you that well-balanced, smooth American-style drive with a rich combination of both vintage and modern tones.
P	0800004A	0	Input	0	0.0	100.0	1.0	30.0			Controls the input sensitivity
P	0800004A	1	Gain	0	0.0	100.0	1.0	30.0			Controls the gain amount
P	0800004A	2	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	0800004A	3	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	0800004A	4	Bass	0	0.0	100.0	1.0	50.0			
P	0800004A	5	Middle	0	0.0	100.0	1.0	50.0			
P	0800004A	6	Treble	0	0.0	100.0	1.0	50.0			
E	0800004B	Hot Kitty Drive	PRE AMP	Drive	Based on the 2nd channel of the famous Bad Cat® Hot Cat 30* amp, the Hot Kitty Drive is a total Class A drive machine. The unique tone finds itself somewhere between British and USA territories with complex mids, tight lows and rich upper harmonics.
P	0800004B	0	Gain	0	0.0	100.0	1.0	30.0			Controls the gain amount
P	0800004B	1	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	0800004B	2	Bass	0	0.0	100.0	1.0	50.0			
P	0800004B	3	Edge	0	0.0	100.0	1.0	50.0			Controls the high and high-mid tone character Dumbell ODS (Mono I/O) Here comes the THE LEGEND! The Dumbell ODS 2 is based on the legendary Dumble® Overdrive Special* amp head (Overdrive section on), providing THAT tone created by lots of legendary jazz/ blues/fusion musicians.
P	0800004B	4	Treble	0	0.0	100.0	1.0	50.0			
E	0800004C	Dumbell ODS 2	PRE AMP	Drive	
P	0800004C	0	Input	0	0.0	100.0	1.0	50.0			
P	0800004C	1	Gain	0	0.0	100.0	1.0	30.0			
P	0800004C	2	Master	0	0.0	100.0	1.0	50.0			
P	0800004C	3	Bass	0	0.0	100.0	1.0	50.0			
P	0800004C	4	Middle	0	0.0	100.0	1.0	50.0			
P	0800004C	5	Treble	0	0.0	100.0	1.0	50.0			
P	0800004C	6	Bright	3	0.0	1.0	1.0	0.0	Off|On		
P	0800004C	7	Fat	3	0.0	1.0	1.0	0.0	Off|On		
P	0800004C	8	Deep	3	0.0	1.0	1.0	0.0	Off|On		
P	0800004C	9	Voice	2	0.0	1.0	1.0	0.0	Rock|Jazz		
E	0800004E	Marshell 900	PRE AMP	Hi Gain	This model is an amp simulator based on the sound characteristics of the legendary Marshall® JCM900 (model 4100, CH B)* amp head. Released in 1990, it was designed to produce more gain, less noise and stainless Marshall® tone.
P	0800004E	0	Gain	0	0.0	100.0	1.0	50.0			Controls the gain amount (pre gain)
P	0800004E	1	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	0800004E	2	Bass	0	0.0	100.0	1.0	50.0			
P	0800004E	3	Middle	0	0.0	100.0	1.0	50.0			
P	0800004E	4	Treble	0	0.0	100.0	1.0	50.0			
E	08000053	Tang R100	PRE AMP	Hi Gain	The Tang R100 is based on the famous Orange® Rockerverb 100™* amp head, Orange®*'s first high gain amplifier. Its unique thick voice has become eternally linked with hard rock/stoner rock.
P	08000053	0	Gain	0	0.0	100.0	1.0	50.0			Controls the gain amount (pre gain)
P	08000053	1	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	08000053	2	Bass	0	0.0	100.0	1.0	50.0			
P	08000053	3	Middle	0	0.0	100.0	1.0	50.0			
P	08000053	4	Treble	0	0.0	100.0	1.0	50.0			
E	08000058	Messe IV Lead	PRE AMP	Hi Gain	The classic Boogie Lead sound...and beyond. This model is based on the legendary Mesa/Boogie® Mark IV™* amp head (LEAD channel). This massive lead tone is one of the most beautifully voiced tones that can always be heard in a mix.
P	08000058	0	Gain	0	0.0	100.0	1.0	50.0			Controls the gain amount
P	08000058	1	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	08000058	2	Bass	0	0.0	100.0	1.0	50.0			
P	08000058	3	Middle	0	0.0	100.0	1.0	50.0			
P	08000058	4	Treble	0	0.0	100.0	1.0	50.0			
P	08000058	6	Fat	3	0.0	1.0	1.0	0.0	Off|On		Switch on to get a fatter sound
P	08000058	7	Bright	3	0.0	1.0	1.0	0.0	Off|On		Switches extra brightness on/off
P	08000058	8	Voicing	2	0.0	1.0	1.0	0.0	Mid Gain|Harmony		Selects from two voicings: Mid Gain (a punchier sound with more mids and distortion)/Harmony (a more balanced sound)
E	08000059	Soloist 100 Lead	PRE AMP	Hi Gain	This model is an amp simulator based on the sound characteristics of the legendary Soldano® SLO100* amp head (OVERDRIVE channel), which set a benchmark for modern amps. The reason you find the sound so familiar is because you've been hearing it on gold records since 1987.
P	08000059	0	Gain	0	0.0	100.0	1.0	50.0			Controls the gain amount (pre gain)
P	08000059	1	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	08000059	2	Bass	0	0.0	100.0	1.0	50.0			
P	08000059	3	Middle	0	0.0	100.0	1.0	50.0			
P	08000059	4	Treble	0	0.0	100.0	1.0	50.0			
E	0800005A	Eddie 51	PRE AMP	Hi Gain	The Eddie 51 is based on a heavy rock
P	0800005A	0	Gain	0	0.0	100.0	1.0	50.0			Controls the gain amount (pre gain)
P	0800005A	1	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	0800005A	2	Bass	0	0.0	100.0	1.0	50.0			
P	0800005A	3	Middle	0	0.0	100.0	1.0	50.0			
P	0800005A	4	Treble	0	0.0	100.0	1.0	50.0			
E	0800005F	Fryman HB	PRE AMP	Hi Gain	Fryman HB is based on a famous UK- style boutique amp head (HBE channel). This is an incredible tone machine based on the classic hot British amps. But this amp is extremely versatile: with some knob tweaking, you'll be amazed by the super tight low ends, sweet mids and rich harmonics.
P	0800005F	0	Gain	0	0.0	100.0	1.0	50.0			Controls the gain amount (pre gain)
P	0800005F	1	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	0800005F	2	Bass	0	0.0	100.0	1.0	50.0			
P	0800005F	3	Middle	0	0.0	100.0	1.0	50.0			
P	0800005F	4	Treble	0	0.0	100.0	1.0	50.0			
P	0800005F	5	Voice	2	0.0	1.0	1.0	0.0	V1|V2		
P	0800005F	6	Fat	3	0.0	1.0	1.0	0.0	Off|On		
P	0800005F	7	C45	3	0.0	1.0	1.0	0.0	Off|On		
E	08000062	Engle Saga 1	PRE AMP	Hi Gain	The Engle Saga 1 is based on the famous ENGL® Savage 120 E610* amp head (Channel 4, contour off). This replica reproduces the iconic modern German rock sound featuring fast response, enhanced headroom and punchy dynamics.
P	08000062	0	Input	0	0.0	100.0	1.0	50.0			Controls the input sensitivity
P	08000062	1	Gain	0	0.0	100.0	1.0	50.0			Controls the gain amount
P	08000062	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	08000062	3	Bass	0	0.0	100.0	1.0	50.0			
P	08000062	4	Middle	0	0.0	100.0	1.0	50.0			
P	08000062	5	Treble	0	0.0	100.0	1.0	50.0			
P	08000062	6	Voice	2	0.0	1.0	1.0	0.0	Rough|Smooth		Selects overall sound character from Rough to Smooth
P	08000062	7	Depth Boost	3	0.0	1.0	1.0	0.0	Off|On		Switches extra resonance on/ off
E	08000063	Engle Saga 2	PRE AMP	Hi Gain	The Engle Saga 2 is based on the famous ENGL® Savage 120 E610* amp head (Channel 4, contour on). This replica reproduces the iconic modern German rock sound featuring fast response, enhanced headroom and punchy dynamics.
P	08000063	0	Input	0	0.0	100.0	1.0	50.0			Controls the input sensitivity
P	08000063	1	Gain	0	0.0	100.0	1.0	50.0			Controls the gain amount
P	08000063	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	08000063	3	Bass	0	0.0	100.0	1.0	50.0			
P	08000063	4	Middle	0	0.0	100.0	1.0	50.0			
P	08000063	5	Treble	0	0.0	100.0	1.0	50.0			
P	08000063	6	Voice	2	0.0	1.0	1.0	0.0	Rough|Smooth		Selects overall sound character from Rough to Smooth
P	08000063	7	Depth Boost	3	0.0	1.0	1.0	0.0	Off|On		Switches extra resonance on/ off
E	08000064	Powerengle Lead	PRE AMP	Hi Gain	The Powerengle Lead is based on the lead channel (Channel 4) of the famous ENGL® Powerball II E645/2* amp head. Truly ideal for modern rock and metal, it features a tight low end, a huge amount of gain, sharp clarity, and great dynamics.
P	08000064	0	Gain	0	0.0	100.0	1.0	50.0			Controls the gain amount (pre gain)
P	08000064	1	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	08000064	2	Bass	0	0.0	100.0	1.0	50.0			
P	08000064	3	Middle	0	0.0	100.0	1.0	50.0			
P	08000064	4	Treble	0	0.0	100.0	1.0	50.0			
E	08000066	Dizzle VH B	PRE AMP	Hi Gain	The Dizzle VH B is based on the 3rd channel of the famous Diezel® VH4* amp head. Born in 1994, the VH4 set an incredibly high benchmark for boutique multi-channel amps, quickly making it a stage and studio standard. B stands for "blue panel" version.
P	08000066	0	Gain	0	0.0	100.0	1.0	50.0			Controls the gain amount (pre gain)
P	08000066	1	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	08000066	2	Bass	0	0.0	100.0	1.0	50.0			
P	08000066	3	Middle	0	0.0	100.0	1.0	50.0			
P	08000066	4	Treble	0	0.0	100.0	1.0	50.0			
E	08000067	Dizzle VH S	PRE AMP	Hi Gain	The Dizzle VH S is based on the 3rd channel of the famous Diezel® VH4* amp head. Born in 1994, the VH4 set an incredibly high benchmark for boutique multi-channel amps, quickly making it a stage and studio standard. S stands for "silver panel" version.
P	08000067	0	Gain	0	0.0	100.0	1.0	50.0			Controls the gain amount (pre gain)
P	08000067	1	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	08000067	2	Bass	0	0.0	100.0	1.0	50.0			
P	08000067	3	Middle	0	0.0	100.0	1.0	50.0			
P	08000067	4	Treble	0	0.0	100.0	1.0	50.0			
E	08000069	Rector Dual V	PRE AMP	Hi Gain	The Rector Dual V is based on an enduring rock' n' roll icon: the legendary Mesa/Boogie® Dual Rectifier® amp head (CH3, vintage). Music industry genres and scenes have come and gone since its first release in early 1990's, but this amp's monolithic heavy sound continues to be the standard for modern heavy rock.
P	08000069	0	Gain	0	0.0	100.0	1.0	50.0			Controls the gain amount (pre gain)
P	08000069	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	08000069	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	08000069	3	Bass	0	0.0	100.0	1.0	50.0			
P	08000069	4	Middle	0	0.0	100.0	1.0	50.0			
P	08000069	5	Treble	0	0.0	100.0	1.0	50.0			
E	0800006A	Rector Dual M	PRE AMP	Hi Gain	The Rector Dual M is based on an enduring rock' n' roll icon: the legendary Mesa/Boogie® Dual Rectifier® amp head (CH3, modern). Music industry genres and scenes have come and gone since its first release in early 1990's, but this amp's monolithic heavy sound continues to be the standard for modern heavy rock.
P	0800006A	0	Gain	0	0.0	100.0	1.0	50.0			Controls the gain amount (pre gain)
P	0800006A	1	Presence	0	0.0	100.0	1.0	50.0			Controls the effect headroom
P	0800006A	2	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	0800006A	3	Bass	0	0.0	100.0	1.0	50.0			
P	0800006A	4	Middle	0	0.0	100.0	1.0	50.0			
P	0800006A	5	Treble	0	0.0	100.0	1.0	50.0			
E	0800006B	Dizzle VH+ B	PRE AMP	Hi Gain	
P	0800006B	0	Gain	0	0.0	100.0	1.0	50.0			
P	0800006B	1	Master	0	0.0	100.0	1.0	50.0			
P	0800006B	2	Bass	0	0.0	100.0	1.0	50.0			
P	0800006B	3	Middle	0	0.0	100.0	1.0	50.0			
P	0800006B	4	Treble	0	0.0	100.0	1.0	50.0			
E	0800006C	Dizzle VH+ S	PRE AMP	Hi Gain	
P	0800006C	0	Gain	0	0.0	100.0	1.0	50.0			
P	0800006C	1	Master	0	0.0	100.0	1.0	50.0			
P	0800006C	2	Bass	0	0.0	100.0	1.0	50.0			
P	0800006C	3	Middle	0	0.0	100.0	1.0	50.0			
P	0800006C	4	Treble	0	0.0	100.0	1.0	50.0			
E	08000070	Boger XT Red V	PRE AMP	Hi Gain	This model is based on the 3rd channel (the red channel) of the famous Bogner ® Ecstasy* head (vintage sound character), which has been a favorite for every style and genre of music since 1992.
P	08000070	0	Gain	0	0.0	100.0	1.0	50.0			Controls the gain amount (pre gain)
P	08000070	1	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	08000070	2	Bass	0	0.0	100.0	1.0	50.0			
P	08000070	3	Middle	0	0.0	100.0	1.0	50.0			
P	08000070	4	Treble	0	0.0	100.0	1.0	50.0			
P	08000070	5	Bright	2	0.0	2.0	1.0	0.0	I|II|III		Controls the effect brightness
P	08000070	6	Plexi Mode	3	0.0	1.0	1.0	0.0	Off|On		Switches Plexi Mode on/off; in Plexi Mode the amp performs like a plexi- style amp
E	08000071	Boger XT Red M	PRE AMP	Hi Gain	This model is based on the 3rd channel (the red channel) of the famous Bogner ® Ecstasy* head (modern sound character), which has been a favorite for every style and genre of music since 1992.
P	08000071	0	Gain	0	0.0	100.0	1.0	50.0			Controls the gain amount (pre gain)
P	08000071	1	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	08000071	2	Bass	0	0.0	100.0	1.0	50.0			
P	08000071	3	Middle	0	0.0	100.0	1.0	50.0			
P	08000071	4	Treble	0	0.0	100.0	1.0	50.0			
P	08000071	5	Bright	2	0.0	2.0	1.0	0.0	I|II|III		Controls the effect brightness
P	08000071	6	Plexi Mode	3	0.0	1.0	1.0	0.0	Off|On		Switches Plexi Mode on/off; in Plexi Mode the amp performs like a plexi- style amp
E	08000074	Ampage Classic	PRE AMP	Bass	The original rock bass sound. The Ampage Classic is based on the legendary Ampeg® SVT* bass amp head. Born in 1969, the rich sounding all- tube monster basically defined the bass sound of rock and roll from then on. We modified the Frequency switch with a modern Ampeg®* design for more tonal flexibility.
P	08000074	0	Gain	0	0.0	100.0	1.0	50.0			Controls the gain amount
P	08000074	1	Bass	0	0.0	100.0	1.0	50.0			
P	08000074	2	Middle	0	0.0	100.0	1.0	50.0			
P	08000074	3	Midrange	2	0.0	4.0	1.0	1.0	220Hz|450Hz|800Hz|1.6kHz|3kHz		Selects the center frequency
P	08000074	4	Treble	0	0.0	100.0	1.0	50.0			
P	08000074	5	Master	0	0.0	100.0	1.0	50.0			Controls the effect output
E	08000075	Ampage Flip	PRE AMP	Bass	The legendary Flip Top is here! Our Ampage Flip is based on the legendary Ampeg® B-15* bass amp head. Originally designed by Jess Oliver, the easy-to- use amp produces incredible round, full-figured tone for which many have deemed it the holy grail of bass amps. Now it's finally within reach!
P	08000075	0	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
P	08000075	1	Bass	0	0.0	100.0	1.0	50.0			
P	08000075	2	Treble	0	0.0	100.0	1.0	50.0			
E	08000076	Alchemy Pre	PRE AMP	Bass	Alchemy Pre is based on the legendary Alembic™ F-2B* rack-mount bass preamp. It recreates the rich, magical tube sound that made the F-2B* a classic. This treatment is not just for bass– it's awesome on guitars (think Gilmour) and more!
P	08000076	0	Volume	0	0.0	100.0	1.0	50.0			Controls the gain amount
P	08000076	1	Bright	3	0.0	1.0	1.0	0.0	Off|On		Switches extra brightness on/off
P	08000076	2	Bass	0	0.0	100.0	1.0	50.0			
P	08000076	3	Middle	0	0.0	100.0	1.0	50.0			
P	08000076	4	Treble	0	0.0	100.0	1.0	50.0			
E	08000077	Voxy Bass	PRE AMP	Bass	The British Invasion bass sound is now available. Voxy Bass is an amp simulator based on the sound characteristics of the legendary VOX®* AC-100* amp head, the amp that McCartney was using in 1965.
P	08000077	0	Volume	0	0.0	100.0	1.0	50.0			Controls the output volume (post gain)
P	08000077	1	Bass	0	0.0	100.0	1.0	50.0			
P	08000077	2	Treble	0	0.0	100.0	1.0	50.0			
E	08000078	Tang Bass	PRE AMP	Bass	The Tang Bass is based on the famous Orange® AD200B* bass amp head, a straight forward amp with huge power. The four 6550 power tubes ensures a ground shaking tone with lots of dynamics.
P	08000078	0	Gain	0	0.0	100.0	1.0	50.0			Controls the effect output and gain amount
P	08000078	1	Master	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	08000078	2	Bass	0	0.0	100.0	1.0	50.0			
P	08000078	3	Middle	0	0.0	100.0	1.0	50.0			
P	08000078	4	Treble	0	0.0	100.0	1.0	50.0			
E	08000079	Messe Bass 400	PRE AMP	Bass	
P	08000079	0	Volume	0	0.0	100.0	1.0	50.0			
P	08000079	1	Master	0	0.0	100.0	1.0	50.0			
P	08000079	2	Bass	0	0.0	100.0	1.0	50.0			
P	08000079	3	Middle	0	0.0	100.0	1.0	50.0			
P	08000079	4	Treble	0	0.0	100.0	1.0	50.0			
E	0800007D	Acoustic Pre	PRE AMP	Acoustic	This model is an acoustic preamp based on the famous AER® Colourizer 2*, which makes dull sounds come alive by enriching your acoustic sound with full dynamics and harmonics.
P	0800007D	1	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0800007D	2	Tone Mix	0	0.0	100.0	1.0	50.0			Controls the tone control balance; set to 0 to disable tone control
P	0800007D	3	Tone Depth	0	0.0	100.0	1.0	50.0			Controls the tone brightness
P	0800007D	4	EQ Freq	0	0.0	100.0	1.0	50.0			Controls the EQ center frequency
P	0800007D	5	EQ Q	0	0.0	100.0	1.0	50.0			Controls the EQ bandwidth
P	0800007D	6	EQ Gain	0	-50.0	50.0	1.0	0.0			Controls the EQ boost/cut amount; set to 50 to keep neutral
P	0800007D	7	EQ Range	2	0.0	1.0	1.0	0.0	F1|F2		Selects from two EQ ranges: f1 (90Hz to 1.6kHz)/f2 (680Hz to 11kHz)
P	0800007D	8	Enhancer	0	0.0	100.0	1.0	50.0			Controls tone enhancement amount; turn to minimum (off) to disable enhancer
E	0800007E	Pendragon Clean+	PRE AMP	Clean	
P	0800007E	0	Gain	0	0.0	100.0	1.0	20.0			
P	0800007E	1	Volume	0	0.0	100.0	1.0	50.0			
P	0800007E	2	Bass	0	0.0	100.0	1.0	50.0			
P	0800007E	3	Middle	0	0.0	100.0	1.0	50.0			
P	0800007E	4	Treble	0	0.0	100.0	1.0	50.0			
E	0800007F	Pendragon Drive	PRE AMP	Drive	The Pendragon Drive is based on the Boost channel of the famous Grindrod® Pendragon PG20C* combo, a masterpiece designed by tube amp guru Steve Grindrod, ex-chief designer of VOX®* & Marshall®*. Delivering you an authentic British tone that is warm and expressive, with some simple dialing you'll get in touch with the legendary UK rock'n'roll scenes. Turn up, stand back and you're ready to rock!
P	0800007F	0	Gain	0	0.0	100.0	1.0	30.0			Controls the gain amount (pre gain)
P	0800007F	1	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output (post gain)
P	0800007F	2	Bass	0	0.0	100.0	1.0	50.0			
P	0800007F	3	Middle	0	0.0	100.0	1.0	50.0			
P	0800007F	4	Treble	0	0.0	100.0	1.0	50.0			
E	08000085	Dumbell ODS 1	PRE AMP	Clean	
P	08000085	0	Gain	0	0.0	100.0	1.0	30.0			
P	08000085	1	Master	0	0.0	100.0	1.0	50.0			
P	08000085	2	Bass	0	0.0	100.0	1.0	50.0			
P	08000085	3	Middle	0	0.0	100.0	1.0	50.0			
P	08000085	4	Treble	0	0.0	100.0	1.0	50.0			
P	08000085	5	Bright	3	0.0	1.0	1.0	0.0	Off|On		
P	08000085	6	Fat	3	0.0	1.0	1.0	0.0	Off|On		
P	08000085	7	Deep	3	0.0	1.0	1.0	0.0	Off|On		
P	08000085	8	Voice	2	0.0	1.0	1.0	0.0	Rock|Jazz		
E	08000087	Brown Super	PRE AMP	Clean	The Brown Super is an amp simulator based on the Fender® Brownface Super- Amp* (6G4 version), one of the first twin- speaker "professional" amp, delivering a touch sensitive, sweet Brownface-era tone.
P	08000087	0	Volume	0	0.0	100.0	1.0	20.0			Controls the effect output and gain amount
P	08000087	1	Output	0	0.0	100.0	1.0	50.0			Controls the effect output
P	08000087	2	Bass	0	0.0	100.0	1.0	50.0			
P	08000087	3	Treble	0	0.0	100.0	1.0	40.0			
E	0800008E	AC Mix CH1	PRE AMP	Acoustic	This model is a dual-channel acoustic preamp based on channel 1 of the AER® Dual Mix 2*, which makes dull sounds come alive by enriching your acoustic sound with full dynamics and harmonics.
P	0800008E	0	Gain	0	0.0	100.0	1.0	50.0			Controls the gain amount
P	0800008E	1	Bass	0	0.0	100.0	1.0	50.0			
P	0800008E	2	Treble	0	0.0	100.0	1.0	50.0			
P	0800008E	3	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
E	0800008F	AC Mix CH2	PRE AMP	Acoustic	This model is a dual-channel acoustic preamp based on channel 2 of the AER® Dual Mix 2*, which makes dull sounds come alive by enriching your acoustic sound with full dynamics and harmonics.
P	0800008F	0	Gain	0	0.0	100.0	1.0	50.0			Controls the gain amount
P	0800008F	1	Bass	0	0.0	100.0	1.0	50.0			
P	0800008F	2	Treble	0	0.0	100.0	1.0	50.0			
P	0800008F	3	Low Cut Freq	0	0.0	100.0	1.0	50.0			Controls the attenuation level of low frequencies
P	0800008F	4	Low Cut	3	0.0	1.0	1.0	0.0	Off|On		Switches the low cut filter on/off
P	0800008F	5	Volume	0	0.0	100.0	1.0	50.0			Controls the effect output
E	08000090	AC MG	PRE AMP	Acoustic	This model is a dual-channel acoustic preamp, ideal for crossover processing of live tones in modern fingerstyle playing. The MG channel is purpose-built for soundhole magnetic pickups, delivering a warm and bright tone.
P	08000090	0	Level	0	0.0	100.0	1.0	50.0			Controls the effect output
E	08000091	AC PZ	PRE AMP	Acoustic	This model is a dual-channel acoustic preamp, ideal for crossover processing of live tones in modern fingerstyle playing. The PZ channel is purpose-built for adhesive piezo pickups, featuring enhanced low-end response.
P	08000091	0	Level	0	0.0	100.0	1.0	50.0			Controls the effect output CAB Guitar Cab S
E	09000000	Voxy 1x10 A	CAB	Guitar Cab S	This model is a cabinet simulator based on the sound characteristics of a VOX®* 1x10" combo cabinet.
P	09000000	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	09000000	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	09000000	2	Volume	0	0.0	100.0	1.0	50.0			
P	09000000	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000000	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000001	Voxy 1x10 B	CAB	Guitar Cab S	This model is a cabinet simulator based on the sound characteristics of a vintage VOX®* 1x10" combo cabinet.
P	09000001	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	09000001	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	09000001	2	Volume	0	0.0	100.0	1.0	50.0			
P	09000001	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000001	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000002	TWD 1x10	CAB	Guitar Cab S	This model is a cabinet simulator based on the sound characteristics of a vintage Fender® Tweed* 1x10" combo cabinet.
P	09000002	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	09000002	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	09000002	2	Volume	0	0.0	100.0	1.0	50.0			
P	09000002	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000002	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000003	Golden 1x10	CAB	Guitar Cab S	This model is a cabinet simulator based on the sound characteristics of a vintage Gibson®* 1x10" combo cabinet.
P	09000003	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	09000003	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	09000003	2	Volume	0	0.0	100.0	1.0	50.0			
P	09000003	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000003	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000004	UK Custom 1x12	CAB	Guitar Cab S	This model is a cabinet simulator based on the sound characteristics of a custom Marshall®* 1x12" cabinet.
P	09000004	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	09000004	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	09000004	2	Volume	0	0.0	100.0	1.0	50.0			
P	09000004	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000004	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000005	TWD 1x12	CAB	Guitar Cab S	This model is a cabinet simulator based on the sound characteristics of a vintage Fender® Tweed* 1x12" combo cabinet.
P	09000005	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	09000005	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	09000005	2	Volume	0	0.0	100.0	1.0	50.0			
P	09000005	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000005	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000006	TWD Dlx 1x12	CAB	Guitar Cab S	This model is a cabinet simulator based on the sound characteristics of a Fender® Tweed Deluxe* 1x12" combo cabinet with a 12-inch Jensen® P12R* speaker.
P	09000006	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	09000006	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	09000006	2	Volume	0	0.0	100.0	1.0	50.0			
P	09000006	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000006	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000007	Black 1x12	CAB	Guitar Cab S	This model is a cabinet simulator based on the sound characteristics of a Fender®* 1x12" combo cabinet with a 12-inch Celestion® Vintage 30®* speaker.
P	09000007	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	09000007	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	09000007	2	Volume	0	0.0	100.0	1.0	50.0			
P	09000007	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000007	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000008	Black Dlx 1x12 A	CAB	Guitar Cab S	This model is a cabinet simulator based on the sound characteristics of a vintage Fender® Deluxe Reverb* 1x12" combo cabinet.
P	09000008	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	09000008	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	09000008	2	Volume	0	0.0	100.0	1.0	50.0			
P	09000008	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000008	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000009	Boger 2x12 A	CAB	Guitar Cab S	This model is a cabinet simulator based on the sound characteristics of a Bogner®* 2x12" cabinet with two 12-inch Celestion® Greenback* speakers.
P	09000009	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	09000009	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	09000009	2	Volume	0	0.0	100.0	1.0	50.0			
P	09000009	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000009	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	0900000A	Glacian 2x12 B	CAB	Guitar Cab S	This model is a cabinet simulator based on the sound characteristics of a Bogner® Shiva* 2x12" cabinet with Celestion® Alnico Gold* speakers.
P	0900000A	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	0900000A	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	0900000A	2	Volume	0	0.0	100.0	1.0	50.0			
P	0900000A	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0900000A	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	0900000B	Tang 2x12 A	CAB	Guitar Cab S	This model is a cabinet simulator based on the sound characteristics of a custom Orange® PPC212* 2x12" cabinet.
P	0900000B	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	0900000B	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	0900000B	2	Volume	0	0.0	100.0	1.0	50.0			
P	0900000B	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0900000B	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	0900000C	Tang 2x12 B	CAB	Guitar Cab S	This model is a cabinet simulator based on the sound characteristics of an Orange® PPC212* 2x12" cabinet.
P	0900000C	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	0900000C	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	0900000C	2	Volume	0	0.0	100.0	1.0	50.0			
P	0900000C	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0900000C	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	0900000D	Messe 2x12	CAB	Guitar Cab S	This model is a cabinet simulator based on the sound characteristics of a custom Mesa/Boogie®* 2x12" cabinet.
P	0900000D	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	0900000D	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	0900000D	2	Volume	0	0.0	100.0	1.0	50.0			
P	0900000D	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0900000D	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	0900000E	Rector 2x12 A	CAB	Guitar Cab S	This model is a cabinet simulator based on the sound characteristics of a Mesa/ Boogie® Rectifier®* 2x12" cabinet with two 12-inch Celestion® Vintage 30®* speakers.
P	0900000E	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	0900000E	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	0900000E	2	Volume	0	0.0	100.0	1.0	50.0			
P	0900000E	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0900000E	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	0900000F	Voxy 2x12 A	CAB	Guitar Cab S	This model is a cabinet simulator based on the sound characteristics of a VOX® AC30* combo cabinet with two 12-inch Celestion® Alnico Blue* speakers.
P	0900000F	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	0900000F	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	0900000F	2	Volume	0	0.0	100.0	1.0	50.0			
P	0900000F	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0900000F	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000010	Voxy 2x12 B	CAB	Guitar Cab S	This model is a cabinet simulator based on the sound characteristics of a VOX® AC30* combo cabinet with two 12-inch Celestion® G12H-30* speakers.
P	09000010	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	09000010	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	09000010	2	Volume	0	0.0	100.0	1.0	50.0			
P	09000010	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000010	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000011	Boger 4x10 A	CAB	Guitar Cab L	This model is a cabinet simulator based on the sound characteristics of a Bogner®* 4x10" cabinet.
P	09000011	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	09000011	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	09000011	2	Volume	0	0.0	100.0	1.0	50.0			
P	09000011	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000011	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000012	Super 4x10 A	CAB	Guitar Cab L	This model is a cabinet simulator based on the sound characteristics of a Fender® Super Reverb* 4x10" cabinet with four 10-inch Jensen®* speakers.
P	09000012	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	09000012	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	09000012	2	Volume	0	0.0	100.0	1.0	50.0			
P	09000012	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000012	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000013	Super 4x10 B	CAB	Guitar Cab L	This model is a cabinet simulator based on the sound characteristics of a vintage Fender® Super Reverb* 4x10" cabinet with Fender®* speakers.
P	09000013	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	09000013	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	09000013	2	Volume	0	0.0	100.0	1.0	50.0			
P	09000013	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000013	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000014	Boger 4x12 A	CAB	Guitar Cab L	This model is a cabinet simulator based on the sound characteristics of a Bogner®* 4x12" cabinet with four 12-inch Celestion® G12T-75* speakers.
P	09000014	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	09000014	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	09000014	2	Volume	0	0.0	100.0	1.0	50.0			
P	09000014	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000014	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000015	Boger 4x12 B	CAB	Guitar Cab L	This model is a cabinet simulator based on the sound characteristics of a Bogner®* 4x12" cabinet with four 12-inch Celestion® Vintage 30®* speakers.
P	09000015	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	09000015	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	09000015	2	Volume	0	0.0	100.0	1.0	50.0			
P	09000015	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000015	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000016	Dizzle 4x12 A	CAB	Guitar Cab L	This model is a cabinet simulator based on the sound characteristics of a Diezel®* 4x12" cabinet with four 12-inch Celestion® G12K-100* speakers.
P	09000016	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	09000016	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	09000016	2	Volume	0	0.0	100.0	1.0	50.0			
P	09000016	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000016	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000017	Dizzle 4x12 B	CAB	Guitar Cab L	This model is a cabinet simulator based on the sound characteristics of a Diezel®* 4x12" cabinet with four 12-inch Celestion® Vintage 30®* speakers.
P	09000017	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	09000017	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	09000017	2	Volume	0	0.0	100.0	1.0	50.0			
P	09000017	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000017	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000018	Eddie 4x12 A	CAB	Guitar Cab L	This model is a cabinet simulator based on the sound characteristics of a EVH® 5150III®* 4x12" cabinet.
P	09000018	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	09000018	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	09000018	2	Volume	0	0.0	100.0	1.0	50.0			
P	09000018	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000018	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000019	Eddie 4x12 B	CAB	Guitar Cab L	This model is a cabinet simulator based on the sound characteristics of a modified EVH® 5150III®* 4x12" cabinet.
P	09000019	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	09000019	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	09000019	2	Volume	0	0.0	100.0	1.0	50.0			
P	09000019	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000019	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	0900001A	Engle 4x12 A	CAB	Guitar Cab L	This model is a cabinet simulator based on the sound characteristics of a ENGL®* 4x12" cabinet with four 12-inch Celestion® Vintage 30®* speakers.
P	0900001A	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	0900001A	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	0900001A	2	Volume	0	0.0	100.0	1.0	50.0			
P	0900001A	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0900001A	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	0900001B	Fryman 4x12 A	CAB	Guitar Cab L	This model is a cabinet simulator based on the sound characteristics of a boutique UK-style brand 4x12" cabinet with four 12-inch Celestion® Greenback* speakers.
P	0900001B	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	0900001B	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	0900001B	2	Volume	0	0.0	100.0	1.0	50.0			
P	0900001B	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0900001B	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	0900001C	Fryman 4x12 B	CAB	Guitar Cab L	This model is a cabinet simulator based on the sound characteristics of a boutique UK-style brand 4x12" cabinet with four 12-inch Celestion® Vintage 30®* speakers.
P	0900001C	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	0900001C	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	0900001C	2	Volume	0	0.0	100.0	1.0	50.0			
P	0900001C	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0900001C	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	0900001D	UK Cream 4x12	CAB	Guitar Cab L	This model is a cabinet simulator based on the sound characteristics of a Marshall®* 4x12" cabinet with four 12-inch Celestion® G12H-30* speakers.
P	0900001D	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	0900001D	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	0900001D	2	Volume	0	0.0	100.0	1.0	50.0			
P	0900001D	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0900001D	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	0900001E	UK Green 4x12	CAB	Guitar Cab L	This model is a cabinet simulator based on the sound characteristics of a vintage Marshall®* 4x12" cabinet with four 12-inch Celestion® Greenback* speakers.
P	0900001E	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	0900001E	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	0900001E	2	Volume	0	0.0	100.0	1.0	50.0			
P	0900001E	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0900001E	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	0900001F	UK Custom 4x12	CAB	Guitar Cab L	This model is a cabinet simulator based on the sound characteristics of a custom vintage Marshall®* 4x12" cabinet with four 12-inch Electro-Voice® EVM12L* speakers.
P	0900001F	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	0900001F	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	0900001F	2	Volume	0	0.0	100.0	1.0	50.0			
P	0900001F	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0900001F	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000020	UK Vintage 4x12	CAB	Guitar Cab L	This model is a cabinet simulator based on the sound characteristics of a vintage Marshall®* 4x12" cabinet with four 12-inch Marshall®* speakers.
P	09000020	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	09000020	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	09000020	2	Volume	0	0.0	100.0	1.0	50.0			
P	09000020	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000020	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000021	UK Black 4x12	CAB	Guitar Cab L	This model is a cabinet simulator based on the sound characteristics of a vintage Marshall®* 4x12" cabinet with four 12-inch Celestion® Blackback* speakers.
P	09000021	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	09000021	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	09000021	2	Volume	0	0.0	100.0	1.0	50.0			
P	09000021	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000021	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000022	Tang 4x12 A	CAB	Guitar Cab L	This model is a cabinet simulator based on the sound characteristics of an Orange® PPC412* 4x12" cabinet.
P	09000022	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	09000022	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	09000022	2	Volume	0	0.0	100.0	1.0	50.0			
P	09000022	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000022	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000023	Tang 4x12 B	CAB	Guitar Cab L	This model is a cabinet simulator based on the sound characteristics of a vintage Orange®* 4x12" cabinet.
P	09000023	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	09000023	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	09000023	2	Volume	0	0.0	100.0	1.0	50.0			
P	09000023	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000023	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000024	Messe 4x12 A	CAB	Guitar Cab L	This model is a cabinet simulator based on the sound characteristics of a Mesa/ Boogie®* 4x12" cabinet with "Vintage Black Shadow" speakers.
P	09000024	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	09000024	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	09000024	2	Volume	0	0.0	100.0	1.0	50.0			
P	09000024	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000024	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000025	Rector 4x12 A	CAB	Guitar Cab L	This model is a cabinet simulator based on the sound characteristics of a custom Mesa/Boogie® Rectifier* 4x12" cabinet with four 12-inch Eminence®* speakers.
P	09000025	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	09000025	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	09000025	2	Volume	0	0.0	100.0	1.0	50.0			
P	09000025	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000025	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000026	Rector 4x12 B	CAB	Guitar Cab L	This model is a cabinet simulator based on the sound characteristics of a Mesa/ Boogie® Rectifier* "Traditional" 4x12" cabinet.
P	09000026	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	09000026	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	09000026	2	Volume	0	0.0	100.0	1.0	50.0			
P	09000026	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000026	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000027	Ampage 2x10 A	CAB	Bass Cab	This model is a cabinet simulator based on the sound characteristics of a vintage Ampeg®* 2x10" cabinet.
P	09000027	0	Mic Type	2	0.0	3.0	1.0	0.0	Dyn 421|Rib 160|Con 87|Mix		
P	09000027	1	Volume	0	0.0	100.0	1.0	50.0			
P	09000027	2	EQ	2	0.0	1.0	1.0	0.0	I|II		
P	09000027	3	Smooth	3	0.0	1.0	1.0	0.0	Off|On		
P	09000027	4	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000027	5	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000028	Ampage 2x10 B	CAB	Bass Cab	This model is a cabinet simulator based on the sound characteristics of an Ampeg® SVT-210AV* 2x10" cabinet.
P	09000028	0	Mic Type	2	0.0	3.0	1.0	0.0	Dyn 421|Rib 160|Con 87|Mix		
P	09000028	1	Volume	0	0.0	100.0	1.0	50.0			
P	09000028	2	EQ	2	0.0	1.0	1.0	0.0	I|II		
P	09000028	3	Smooth	3	0.0	1.0	1.0	0.0	Off|On		
P	09000028	4	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000028	5	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000029	Ampage 4x10 A	CAB	Bass Cab	This model is a cabinet simulator based on the sound characteristics of a vintage Ampeg®* 4x10" cabinet.
P	09000029	0	Mic Type	2	0.0	3.0	1.0	0.0	Dyn 421|Rib 160|Con 87|Mix		
P	09000029	1	Volume	0	0.0	100.0	1.0	50.0			
P	09000029	2	EQ	2	0.0	1.0	1.0	0.0	I|II		
P	09000029	3	Smooth	3	0.0	1.0	1.0	0.0	Off|On		
P	09000029	4	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000029	5	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	0900002A	Ampage 4x10 B	CAB	Bass Cab	This model is a cabinet simulator based on the sound characteristics of an Ampeg® SVT-410HLF* 4x10" cabinet.
P	0900002A	0	Mic Type	2	0.0	3.0	1.0	0.0	Dyn 421|Rib 160|Con 87|Mix		
P	0900002A	1	Volume	0	0.0	100.0	1.0	50.0			
P	0900002A	2	EQ	2	0.0	1.0	1.0	0.0	I|II		
P	0900002A	3	Smooth	3	0.0	1.0	1.0	0.0	Off|On		
P	0900002A	4	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0900002A	5	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	0900002B	Voxy GRN 1x10	CAB	Guitar Cab S	This model is a cabinet simulator based on the sound characteristics of a VOX®* 1x10" combo cabinet with a 10-inch Celestion® Greenback* speaker.
P	0900002B	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	0900002B	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	0900002B	2	Volume	0	0.0	100.0	1.0	50.0			
P	0900002B	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0900002B	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	0900002C	Voxy Custom 1x10	CAB	Guitar Cab S	This model is a cabinet simulator based on the sound characteristics of a custom VOX® AC4* combo cabinet.
P	0900002C	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	0900002C	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	0900002C	2	Volume	0	0.0	100.0	1.0	50.0			
P	0900002C	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0900002C	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	0900002D	TWD VN 1x10	CAB	Guitar Cab S	This model is a cabinet simulator based on the sound characteristics of a custom Fender® Tweed* 1x10" combo cabinet with a 10-inch Celestion® G10 Vintage* speaker.
P	0900002D	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	0900002D	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	0900002D	2	Volume	0	0.0	100.0	1.0	50.0			
P	0900002D	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0900002D	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	0900002E	Golden 1x12	CAB	Guitar Cab S	This model is a cabinet simulator based on the sound characteristics of a vintage Gibson®* 1x12" combo cabinet.
P	0900002E	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	0900002E	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	0900002E	2	Volume	0	0.0	100.0	1.0	50.0			
P	0900002E	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0900002E	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000032	Black Dlx 1x12 C	CAB	Guitar Cab S	This model is a cabinet simulator based on the sound characteristics of a Fender® Deluxe Reverb* 1x12" combo cabinet with a custom speaker.
P	09000032	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	09000032	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	09000032	2	Volume	0	0.0	100.0	1.0	50.0			
P	09000032	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000032	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000035	Black Dlx 1x12 B	CAB	Guitar Cab S	This model is a cabinet simulator based on the sound characteristics of a Fender® Deluxe Reverb* 1x12" combo cabinet with a Jensen® C12R* speaker.
P	09000035	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	09000035	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	09000035	2	Volume	0	0.0	100.0	1.0	50.0			
P	09000035	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000035	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000036	Boger 2x12 B	CAB	Guitar Cab S	This model is a cabinet simulator based on the sound characteristics of a Bogner®* 2x12" cabinet with two 12-inch Celestion® Vintage 30®* speakers.
P	09000036	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	09000036	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	09000036	2	Volume	0	0.0	100.0	1.0	50.0			
P	09000036	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000036	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000037	Glacian 2x12 A	CAB	Guitar Cab S	This model is a cabinet simulator based on the sound characteristics of a Bogner® Shiva* 2x12" cabinet.
P	09000037	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	09000037	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	09000037	2	Volume	0	0.0	100.0	1.0	50.0			
P	09000037	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000037	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000038	Rector 2x12 B	CAB	Guitar Cab S	This model is a cabinet simulator based on the sound characteristics of a Mesa/ Boogie® Rectifier®* 2x12" cabinet with two 12-inch Celestion® G12H-30®* speakers.
P	09000038	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	09000038	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	09000038	2	Volume	0	0.0	100.0	1.0	50.0			
P	09000038	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000038	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	0900003B	Rector 2x12 C	CAB	Guitar Cab S	This model is a cabinet simulator based on the sound characteristics of a modified Mesa/Boogie® Rectifier®* 2x12" cabinet with two 12-inch Celestion® G12M®* speakers.
P	0900003B	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	0900003B	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	0900003B	2	Volume	0	0.0	100.0	1.0	50.0			
P	0900003B	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0900003B	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	0900003E	Voxy Cream 2x12	CAB	Guitar Cab S	This model is a cabinet simulator based on the sound characteristics of a VOX® AC30* combo cabinet with two 12-inch Celestion® Alnico Cream* speakers.
P	0900003E	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	0900003E	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	0900003E	2	Volume	0	0.0	100.0	1.0	50.0			
P	0900003E	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0900003E	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	0900003F	Voxy Gold 2x12	CAB	Guitar Cab S	This model is a cabinet simulator based on the sound characteristics of a VOX® AC30* combo cabinet with two 12-inch Celestion® Alnico Gold* speakers. Guitar Cab L
P	0900003F	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		Selects from different microphone simulations*: -Dyn 57: Based on Shure® SM57 -Dyn 421: Based on Sennheiser® MD421 -Rib 121: Based on Royal® R121 -Rib 160: Based on Beyerdynamic® M160 -Con 87: Based on Neumann® U87 -Con 414: Based on AKG® C414 -Mix 1: Shure® SM57+Sennheiser® MD421 combo -Mix 2: Shure® SM57+ Royal® R121 combo -Mix 3: Sennheiser® MD421+Royal® R121 combo -Mix 4: Multi-mic combo
P	0900003F	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		Selects from 6 microphone positioning variations
P	0900003F	2	Volume	0	0.0	100.0	1.0	50.0			Controls the output volume
P	0900003F	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0900003F	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000040	Voxy Green 2x12	CAB	Guitar Cab S	This model is a cabinet simulator based on the sound characteristics of a VOX® AC30* combo cabinet with two 12-inch Celestion® Greenback* speakers.
P	09000040	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	09000040	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	09000040	2	Volume	0	0.0	100.0	1.0	50.0			
P	09000040	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000040	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000042	Boger 4x10 B	CAB	Guitar Cab L	This model is a cabinet simulator based on the sound characteristics of a modified Bogner®* 4x10" cabinet.
P	09000042	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	09000042	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	09000042	2	Volume	0	0.0	100.0	1.0	50.0			
P	09000042	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000042	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000044	Engle 4x12 B	CAB	Guitar Cab L	This model is a cabinet simulator based on the sound characteristics of a ENGL®* 4x12" cabinet with four 12-inch Celestion® Greenback* speakers.
P	09000044	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	09000044	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	09000044	2	Volume	0	0.0	100.0	1.0	50.0			
P	09000044	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000044	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	0900004C	UK Check 4x12	CAB	Guitar Cab L	This model is a cabinet simulator based on the sound characteristics of a vintage Marshall®* "Checkboard" 4x12" cabinet.
P	0900004C	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	0900004C	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	0900004C	2	Volume	0	0.0	100.0	1.0	50.0			
P	0900004C	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0900004C	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000050	UK 82 4x12	CAB	Guitar Cab L	This model is a cabinet simulator based on the sound characteristics of a Marshall® 1982B* 4x12" cabinet.
P	09000050	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	09000050	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	09000050	2	Volume	0	0.0	100.0	1.0	50.0			
P	09000050	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000050	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000051	Tang 4x12 C	CAB	Guitar Cab L	This model is a cabinet simulator based on the sound characteristics of a custom vintage Orange®* 4x12" cabinet.
P	09000051	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	09000051	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	09000051	2	Volume	0	0.0	100.0	1.0	50.0			
P	09000051	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000051	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000053	Messe 4x12 B	CAB	Guitar Cab L	This model is a cabinet simulator based on the sound characteristics of a Mesa/ Boogie®* 4x12" cabinet with four 12-inch Celestion® Vintage 30®* speakers.
P	09000053	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	09000053	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	09000053	2	Volume	0	0.0	100.0	1.0	50.0			
P	09000053	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000053	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000059	Rector 4x12 D	CAB	Guitar Cab L	This model is a cabinet simulator based on the sound characteristics of a custom Mesa/Boogie® Rectifier* 4x12" cabinet with four 12-inch Celestion® G12M-65®* speakers. Bass Cab
P	09000059	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		Selects from different microphone simulations*: -Dyn 421: Based on Sennheiser® MD421 -Rib 160: Based on Beyerdynamic® M160 -Con 87: Based on Neumann® U87 -Mix: Multi-mic combo
P	09000059	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	09000059	2	Volume	0	0.0	100.0	1.0	50.0			Controls the output volume
P	09000059	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000059	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	0900005A	Rector 4x12 C	CAB	Guitar Cab L	This model is a cabinet simulator based on the sound characteristics of a Mesa/ Boogie® Rectifier* "Oversized" 4x12" cabinet.
P	0900005A	0	Mic Type	2	0.0	9.0	1.0	0.0	Dyn 57|Dyn 421|Rib 121|Rib 160|Con 87|Con 414|Mix 1|Mix 2|Mix 3|Mix 4		
P	0900005A	1	Position	2	0.0	5.0	1.0	0.0	Center|Near Center|Cap Edge|Cone|Near Edge|Edge		
P	0900005A	2	Volume	0	0.0	100.0	1.0	50.0			
P	0900005A	3	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0900005A	4	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	0900005F	Ampage 2x10 C	CAB	Bass Cab	This model is a cabinet simulator based on the sound characteristics of a modified vintage Ampeg®* 2x10" cabinet.
P	0900005F	0	Mic Type	2	0.0	3.0	1.0	0.0	Dyn 421|Rib 160|Con 87|Mix		
P	0900005F	1	Volume	0	0.0	100.0	1.0	50.0			
P	0900005F	2	EQ	2	0.0	1.0	1.0	0.0	I|II		
P	0900005F	3	Smooth	3	0.0	1.0	1.0	0.0	Off|On		
P	0900005F	4	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0900005F	5	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000060	Ampage 2x10 D	CAB	Bass Cab	This model is a cabinet simulator based on the sound characteristics of a Ampeg® SVT-210AV* 2x10" cabinet with Ampeg®* speakers.
P	09000060	0	Mic Type	2	0.0	3.0	1.0	0.0	Dyn 421|Rib 160|Con 87|Mix		
P	09000060	1	Volume	0	0.0	100.0	1.0	50.0			
P	09000060	2	EQ	2	0.0	1.0	1.0	0.0	I|II		
P	09000060	3	Smooth	3	0.0	1.0	1.0	0.0	Off|On		
P	09000060	4	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000060	5	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000063	Ampage 4x10 C	CAB	Bass Cab	This model is a cabinet simulator based on the sound characteristics of a modified Ampeg® SVT-410HLF* 4x10" cabinet.
P	09000063	0	Mic Type	2	0.0	3.0	1.0	0.0	Dyn 421|Rib 160|Con 87|Mix		
P	09000063	1	Volume	0	0.0	100.0	1.0	50.0			
P	09000063	2	EQ	2	0.0	1.0	1.0	0.0	I|II		
P	09000063	3	Smooth	3	0.0	1.0	1.0	0.0	Off|On		
P	09000063	4	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000063	5	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	09000066	Ampage 4x10 D	CAB	Bass Cab	This model is a cabinet simulator based on the sound characteristics of a modified vintage Ampeg®* 4x10" cabinet. IR
P	09000066	0	Mic Type	2	0.0	3.0	1.0	0.0	Dyn 421|Rib 160|Con 87|Mix		
P	09000066	1	Volume	0	0.0	100.0	1.0	50.0			Controls the output volume
P	09000066	2	EQ	2	0.0	1.0	1.0	0.0	I|II		
P	09000066	3	Smooth	3	0.0	1.0	1.0	0.0	Off|On		
P	09000066	4	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	09000066	5	Hi Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
E	0A00003C	Dreadnought 1	IR	Acoustic IR	This model is an acoustic simulator based on the sound characteristics of a Dreadnought steel-string acoustic guitar.
P	0A00003C	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A00003C	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A00003C	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A00003C	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A00003D	Dreadnought 2	IR	Acoustic IR	This model is an acoustic simulator based on the sound characteristics of a Dreadnought steel-string acoustic guitar.
P	0A00003D	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A00003D	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A00003D	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A00003D	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A00003E	Orchestral	IR	Acoustic IR	This model is an acoustic simulator based on the sound characteristics of a OM type steel-string acoustic guitar.
P	0A00003E	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A00003E	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A00003E	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A00003E	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A00003F	Jumbo	IR	Acoustic IR	This model is an acoustic simulator based on the sound characteristics of a jumbo style steel-string acoustic guitar.
P	0A00003F	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A00003F	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A00003F	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A00003F	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A000040	Hum Bird	IR	Acoustic IR	This model is an acoustic simulator based on the sound characteristics of an iconic "H-Bird" steel-string acoustic guitar.
P	0A000040	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A000040	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A000040	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A000040	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A000041	Auditorium	IR	Acoustic IR	This model is an acoustic simulator based on the sound characteristics of a GA type steel-string acoustic guitar.
P	0A000041	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A000041	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A000041	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A000041	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A000042	Classical	IR	Acoustic IR	This model is an acoustic simulator based on the sound characteristics of a classical guitar.
P	0A000042	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A000042	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A000042	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A000042	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A000043	Mandolin	IR	Acoustic IR	This model is an acoustic simulator based on the sound characteristics of a mandolin.
P	0A000043	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A000043	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A000043	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A000043	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A000044	Fretless Bass	IR	Acoustic IR	This model is an acoustic simulator based on the sound characteristics of a fretless acousitc bass guitar.
P	0A000044	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A000044	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A000044	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A000044	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A000045	Double Bass	IR	Acoustic IR	This model is an acoustic simulator based on the sound characteristics of a double bass. Celestion® IR
P	0A000045	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A000045	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A000045	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A000045	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A000046	Blue 1x12 Close	IR	Celestion® IR	This IR is based on the sound characteristics of a 1x12 close back cabinet with one 12-inch Celestion® Alnico Blue* speaker, captured by a set of carefully balanced studio microphones.
P	0A000046	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A000046	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A000046	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A000046	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A000047	Blue 1x12 Open	IR	Celestion® IR	This IR is based on the sound characteristics of a 1x12 open back cabinet with one 12-inch Celestion® Alnico Blue* speaker, captured by a set of carefully balanced studio microphones.
P	0A000047	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A000047	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A000047	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A000047	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A000048	G12H-C 1x12 Close	IR	Celestion® IR	This IR is based on the sound characteristics of a 1x12 close back cabinet with one 12-inch Celestion® G12H Creamback* speaker, captured by a set of carefully balanced studio microphones.
P	0A000048	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A000048	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A000048	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A000048	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A000049	G12H-C 1x12 Open	IR	Celestion® IR	This IR is based on the sound characteristics of a 1x12 open back cabinet with one 12-inch Celestion® G12H Creamback* speaker, captured by a set of carefully balanced studio microphones.
P	0A000049	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A000049	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A000049	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A000049	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A00004A	Blue 2x12 Close	IR	Celestion® IR	This IR is based on the sound characteristics of a 2x12 close back cabinet with two 12-inch Celestion® Alnico Blue* speakers, captured by a set of carefully balanced studio microphones.
P	0A00004A	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A00004A	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A00004A	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A00004A	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A00004B	Blue 2x12 Open	IR	Celestion® IR	This IR is based on the sound characteristics of a 2x12 open back cabinet with two 12-inch Celestion® Alnico Blue* speakers, captured by a set of carefully balanced studio microphones.
P	0A00004B	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A00004B	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A00004B	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A00004B	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A00004C	G12H-A 2x12 Close	IR	Celestion® IR	This IR is based on the sound characteristics of a 2x12 close back cabinet with two 12-inch Celestion® G12H Anniversary* speakers, captured by a set of carefully balanced studio microphones.
P	0A00004C	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A00004C	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A00004C	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A00004C	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A00004D	G12H-A 2x12 Open	IR	Celestion® IR	This IR is based on the sound characteristics of a 2x12 open back cabinet with two 12-inch Celestion® G12H Anniversary* speakers, captured by a set of carefully balanced studio microphones.
P	0A00004D	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A00004D	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A00004D	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A00004D	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A00004E	G12H-C 2x12 Close	IR	Celestion® IR	This IR is based on the sound characteristics of a 2x12 close back cabinet with two 12-inch Celestion® G12H Creamback* speakers, captured by a set of carefully balanced studio microphones.
P	0A00004E	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A00004E	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A00004E	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A00004E	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A00004F	G12H-C 2x12 Open	IR	Celestion® IR	This IR is based on the sound characteristics of a 2x12 open back cabinet with two 12-inch Celestion® G12H Creamback* speakers, captured by a set of carefully balanced studio microphones.
P	0A00004F	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A00004F	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A00004F	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A00004F	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A000050	G12M-C 2x12 Close	IR	Celestion® IR	This IR is based on the sound characteristics of a 2x12 close back cabinet with two 12-inch Celestion® G12M Creamback* speakers, captured by a set of carefully balanced studio microphones.
P	0A000050	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A000050	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A000050	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A000050	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A000051	G12M-C 2x12 Open	IR	Celestion® IR	This IR is based on the sound characteristics of a 2x12 open back cabinet with two 12-inch Celestion® G12M Creamback* speakers, captured by a set of carefully balanced studio microphones.
P	0A000051	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A000051	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A000051	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A000051	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A000052	Green 2x12	IR	Celestion® IR	This IR is based on the sound characteristics of a 2x12 close back cabinet with two 12-inch Celestion® G12M Greenback* speakers, captured by a set of carefully balanced studio microphones.
P	0A000052	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A000052	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A000052	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A000052	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A000053	V30 2x12	IR	Celestion® IR	This IR is based on the sound characteristics of a 2x12 close back cabinet with two 12-inch Celestion® Vintage 30®* speakers, captured by a set of carefully balanced studio microphones.
P	0A000053	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A000053	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A000053	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A000053	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A000054	G12-65 4x12	IR	Celestion® IR	This IR is based on the sound characteristics of a 4x12 close back cabinet with four 12-inch Celestion® G12-65* speakers, captured by a set of carefully balanced studio microphones.
P	0A000054	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A000054	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A000054	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A000054	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A000055	G12H-A 4x12	IR	Celestion® IR	This IR is based on the sound characteristics of a 4x12 close back cabinet with four 12-inch Celestion® G12H Anniversary* speakers, captured by a set of carefully balanced studio microphones.
P	0A000055	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A000055	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A000055	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A000055	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A000056	G12H-C 4x12	IR	Celestion® IR	This IR is based on the sound characteristics of a 4x12 close back cabinet with four 12-inch Celestion® G12H Creamback* speakers, captured by a set of carefully balanced studio microphones.
P	0A000056	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A000056	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A000056	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A000056	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A000057	G12M-C 4x12	IR	Celestion® IR	This IR is based on the sound characteristics of a 4x12 close back cabinet with four 12-inch Celestion® G12M Creamback* speakers, captured by a set of carefully balanced studio microphones.
P	0A000057	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A000057	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A000057	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A000057	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A000058	Green 4x12	IR	Celestion® IR	This IR is based on the sound characteristics of a 4x12 close back cabinet with four 12-inch Celestion® G12M Greenback* speakers, captured by a set of carefully balanced studio microphones.
P	0A000058	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A000058	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A000058	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A000058	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A000059	V30 4x12	IR	Celestion® IR	This IR is based on the sound characteristics of a 4x12 close back cabinet with four 12-inch Celestion® Vintage 30®* speakers, captured by a set of carefully balanced studio microphones. User IR 1~50 (Mono I/O) This is for loading your own IR file by clicking "Import IR file" button. The IR file should be a 24-bit 44.1kHz mono WAV file. EQ
P	0A000059	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A000059	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A000059	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A000059	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A100000	User IR 1	IR	User IR	
P	0A100000	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A100000	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A100000	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A100000	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A100001	User IR 2	IR	User IR	
P	0A100001	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A100001	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A100001	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A100001	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A100002	User IR 3	IR	User IR	
P	0A100002	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A100002	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A100002	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A100002	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A100003	User IR 4	IR	User IR	
P	0A100003	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A100003	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A100003	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A100003	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A100004	User IR 5	IR	User IR	
P	0A100004	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A100004	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A100004	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A100004	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A100005	User IR 6	IR	User IR	
P	0A100005	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A100005	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A100005	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A100005	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A100006	User IR 7	IR	User IR	
P	0A100006	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A100006	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A100006	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A100006	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A100007	User IR 8	IR	User IR	
P	0A100007	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A100007	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A100007	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A100007	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A100008	User IR 9	IR	User IR	
P	0A100008	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A100008	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A100008	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A100008	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A100009	User IR 10	IR	User IR	
P	0A100009	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A100009	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A100009	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A100009	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A10000A	User IR 11	IR	User IR	
P	0A10000A	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A10000A	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A10000A	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A10000A	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A10000B	User IR 12	IR	User IR	
P	0A10000B	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A10000B	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A10000B	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A10000B	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A10000C	User IR 13	IR	User IR	
P	0A10000C	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A10000C	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A10000C	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A10000C	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A10000D	User IR 14	IR	User IR	
P	0A10000D	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A10000D	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A10000D	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A10000D	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A10000E	User IR 15	IR	User IR	
P	0A10000E	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A10000E	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A10000E	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A10000E	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A10000F	User IR 16	IR	User IR	
P	0A10000F	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A10000F	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A10000F	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A10000F	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A100010	User IR 17	IR	User IR	
P	0A100010	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A100010	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A100010	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A100010	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A100011	User IR 18	IR	User IR	
P	0A100011	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A100011	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A100011	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A100011	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A100012	User IR 19	IR	User IR	
P	0A100012	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A100012	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A100012	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A100012	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A100013	User IR 20	IR	User IR	
P	0A100013	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A100013	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A100013	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A100013	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A100014	User IR 21	IR	User IR	
P	0A100014	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A100014	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A100014	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A100014	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A100015	User IR 22	IR	User IR	
P	0A100015	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A100015	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A100015	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A100015	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A100016	User IR 23	IR	User IR	
P	0A100016	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A100016	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A100016	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A100016	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A100017	User IR 24	IR	User IR	
P	0A100017	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A100017	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A100017	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A100017	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A100018	User IR 25	IR	User IR	
P	0A100018	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A100018	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A100018	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A100018	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A100019	User IR 26	IR	User IR	
P	0A100019	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A100019	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A100019	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A100019	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A10001A	User IR 27	IR	User IR	
P	0A10001A	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A10001A	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A10001A	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A10001A	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A10001B	User IR 28	IR	User IR	
P	0A10001B	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A10001B	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A10001B	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A10001B	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A10001C	User IR 29	IR	User IR	
P	0A10001C	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A10001C	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A10001C	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A10001C	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A10001D	User IR 30	IR	User IR	
P	0A10001D	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A10001D	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A10001D	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A10001D	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A10001E	User IR 31	IR	User IR	
P	0A10001E	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A10001E	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A10001E	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A10001E	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A10001F	User IR 32	IR	User IR	
P	0A10001F	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A10001F	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A10001F	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A10001F	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A100020	User IR 33	IR	User IR	
P	0A100020	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A100020	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A100020	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A100020	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A100021	User IR 34	IR	User IR	
P	0A100021	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A100021	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A100021	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A100021	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A100022	User IR 35	IR	User IR	
P	0A100022	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A100022	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A100022	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A100022	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A100023	User IR 36	IR	User IR	
P	0A100023	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A100023	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A100023	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A100023	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A100024	User IR 37	IR	User IR	
P	0A100024	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A100024	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A100024	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A100024	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A100025	User IR 38	IR	User IR	
P	0A100025	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A100025	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A100025	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A100025	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A100026	User IR 39	IR	User IR	
P	0A100026	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A100026	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A100026	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A100026	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A100027	User IR 40	IR	User IR	
P	0A100027	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A100027	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A100027	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A100027	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A100028	User IR 41	IR	User IR	
P	0A100028	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A100028	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A100028	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A100028	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A100029	User IR 42	IR	User IR	
P	0A100029	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A100029	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A100029	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A100029	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A10002A	User IR 43	IR	User IR	
P	0A10002A	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A10002A	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A10002A	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A10002A	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A10002B	User IR 44	IR	User IR	
P	0A10002B	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A10002B	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A10002B	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A10002B	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A10002C	User IR 45	IR	User IR	
P	0A10002C	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A10002C	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A10002C	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A10002C	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A10002D	User IR 46	IR	User IR	
P	0A10002D	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A10002D	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A10002D	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A10002D	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A10002E	User IR 47	IR	User IR	
P	0A10002E	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A10002E	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A10002E	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A10002E	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A10002F	User IR 48	IR	User IR	
P	0A10002F	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A10002F	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A10002F	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A10002F	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A100030	User IR 49	IR	User IR	
P	0A100030	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A100030	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A100030	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A100030	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0A100031	User IR 50	IR	User IR	
P	0A100031	1	Volume	0	0.0	100.0	1.0	50.0			
P	0A100031	5	Low Cut	0	19.0	2000.0	1.0	19.0		Hz	
P	0A100031	6	High Cut	0	2000.0	20001.0	1.0	20001.0		Hz	
P	0A100031	7	Resolution	2	0.0	1.0	1.0	0.0	Normal|High		
E	0B00000D	Sweetie	DLY	Delay	This model produces THAT legendary warm, natural analog BBD delay peal sound (the pedal with a wine red chassis and REPEAT RATE control) which is highly praised by musicians. Now the legend is back! You can use Tap Tempo function to control the delay time by turning on the Sync switch. When the Sync switch is on, turn the Time knob to set a proper tap divide value. The default value is 1/4 (no division).
P	0B00000D	0	Mix	0	0.0	100.0	1.0	20.0			Controls the wet/dry signal ratio
P	0B00000D	1	Time	0	20.0	4000.0	1.0	500.0		ms	Controls the delay time
P	0B00000D	2	Feedback	0	0.0	100.0	1.0	30.0			Controls the amount of feedback
P	0B00000D	3	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
P	0B00000D	4	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0B00000E	Recaller	DLY	Delay	Like syrup on waffles. This model is based on the legendary Electro-Harmonix?Deluxe Memory Man?Solid State Echo/Analog Delay Line* pedal (early 4-knob "Blue Face" version with SAD1024 IC), the godfather of analog delay. Dig in and see how one pedal can fill in everything that's still missing in your hit song. You can use Tap Tempo function to control the delay time by turning on the Sync switch. When the Sync switch is on, turn the Time knob to set a proper tap divide value. The default value is 1/4 (no division).
P	0B00000E	0	Mix	0	0.0	100.0	1.0	20.0			Controls the wet/dry signal ratio
P	0B00000E	1	Time	0	20.0	4000.0	1.0	500.0		ms	Controls the delay time
P	0B00000E	2	Feedback	0	0.0	100.0	1.0	30.0			Controls the amount of feedback
P	0B00000E	3	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
P	0B00000E	4	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0B000010	Ekopress 80	DLY	Delay	The Ekopress 80 is based on the legendary Maxon?AD80 Analog Delay* pedal (early MN3005 version). True to its bloodline, it is indubitably the expressway to analog heaven. Ekopress 80 features a smooth, organic analog delay tone with great dynamic response and slightly lo- fi'd repeats. You can use Tap Tempo function to control the delay time by turning on the Sync switch. When the Sync switch is on, turn the Time knob to set a proper tap divide value. The default value is 1/4 (no division).
P	0B000010	0	Mix	0	0.0	100.0	1.0	20.0			Controls the wet/dry signal ratio
P	0B000010	1	Time	0	20.0	4000.0	1.0	500.0		ms	Controls the delay time
P	0B000010	2	Feedback	0	0.0	100.0	1.0	30.0			Controls the amount of feedback
P	0B000010	3	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
P	0B000010	4	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0B000011	Ekopress 900	DLY	Delay	Get on the expressway to pure analog heaven! The Ekopress 900 is based on the legendary Maxon?AD900 Analog Delay* pedal. The tone is pure, rich, and clear, and it faithfully reacts to your playing style. You can use Tap Tempo function to control the delay time by turning on the Sync switch. When the Sync switch is on, turn the Time knob to set a proper tap divide value. The default value is 1/4 (no division).
P	0B000011	0	Mix	0	0.0	100.0	1.0	20.0			Controls the wet/dry signal ratio
P	0B000011	1	Time	0	20.0	4000.0	1.0	500.0		ms	Controls the delay time
P	0B000011	2	Feedback	0	0.0	100.0	1.0	30.0			Controls the amount of feedback
P	0B000011	3	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
P	0B000011	4	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0B000012	Ekopress 999	DLY	Delay	Cruise the expressway to pure analog heaven! The Ekopress 999 is based on the legendary Maxon?AD999 Analog Delay* pedal which provides a warm, rich, organic analog delay tone with some dynamic distortion on the repeats. Crank the Feedback knob to get into sweet self-oscillation, which sounds different than its brother, Ekopress 900. You can use Tap Tempo function to control the delay time by turning on the Sync switch. When the Sync switch is on, turn the Time knob to set a proper tap divide value. The default value is 1/4 (no division).
P	0B000012	0	Mix	0	0.0	100.0	1.0	20.0			Controls the wet/dry signal ratio
P	0B000012	1	Time	0	20.0	4000.0	1.0	500.0		ms	Controls the delay time
P	0B000012	2	Feedback	0	0.0	100.0	1.0	30.0			Controls the amount of feedback
P	0B000012	3	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
P	0B000012	4	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0B00001A	Analog Delay M	DLY	Delay	This is a mono analog delay model that captures the sound of a vintage analog
P	0B00001A	0	Mix	0	0.0	100.0	1.0	20.0			Controls the wet/dry signal ratio
P	0B00001A	1	Time	0	20.0	4000.0	1.0	500.0		ms	Controls the delay time
P	0B00001A	2	Feedback	0	-100.0	100.0	1.0	20.0			Controls the amount of feedback
P	0B00001A	3	Level	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0B00001A	4	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
P	0B00001A	5	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0B00001B	Analog Delay S	DLY	Delay	This is a stereo analog delay model that captures the sound of a vintage analog
P	0B00001B	0	Mix	0	0.0	100.0	1.0	20.0			Controls the wet/dry signal ratio
P	0B00001B	1	Time	0	20.0	4000.0	1.0	500.0		ms	Controls the delay time of left channel
P	0B00001B	2	Feedback	0	-100.0	100.0	1.0	20.0			Controls the amount of feedback Time R%: Controls the delay time of right channel (time ratio of left channel)
P	0B00001B	3	Time R%	0	1.0	100.0	0.1	61.8		%	
P	0B00001B	4	Spread	0	-100.0	100.0	1.0	100.0			Controls the effect stereo width
P	0B00001B	5	Level	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0B00001B	6	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
P	0B00001B	7	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0B00001C	BBD Delay M	DLY	Delay	This is a mono analog delay model that captures the sound of a BBD based analog delay machine that is warm, smooth, rounded due to the limitation of BBD chips. You can use Tap Tempo function to control the delay time by turning on the Sync switch. When the Sync switch is on, turn the Time knob to set a proper tap divide value. The default value is 1/4 (no division).
P	0B00001C	0	Mix	0	0.0	100.0	1.0	20.0			Controls the wet/dry signal ratio
P	0B00001C	1	Time	0	20.0	4000.0	1.0	500.0		ms	Controls the delay time
P	0B00001C	2	Feedback	0	-100.0	100.0	1.0	20.0			Controls the amount of feedback
P	0B00001C	3	Level	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0B00001C	4	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
P	0B00001C	5	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0B00001D	BBD Delay S	DLY	Delay	This is a stereo analog delay model that captures the sound of a BBD based analog delay machine that is warm, smooth, rounded due to the limitation of BBD chips. You can use Tap Tempo function to control the delay time by turning on the Sync switch. When the Sync switch is on, turn the Time knob to set a proper tap divide value. The default value is 1/4 (no division).
P	0B00001D	0	Mix	0	0.0	100.0	1.0	20.0			Controls the wet/dry signal ratio
P	0B00001D	1	Time	0	20.0	4000.0	1.0	500.0		ms	Controls the delay time of left channel
P	0B00001D	2	Feedback	0	-100.0	100.0	1.0	20.0			Controls the amount of feedback Time R%: Controls the delay time of right channel (time ratio of left channel)
P	0B00001D	3	Time R%	0	1.0	100.0	0.1	61.8		%	
P	0B00001D	4	Spread	0	-100.0	100.0	1.0	100.0			Controls the effect stereo width
P	0B00001D	5	Level	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0B00001D	6	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
P	0B00001D	7	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0B00001E	Digital Delay M	DLY	Delay	This model is a mono digital delay that produces a pure clean delay sound, clear and accurate. You can use Tap Tempo function to control the delay time by turning on the Sync switch. When the Sync switch is on, turn the Time knob to set a proper tap divide value. The default value is 1/4 (no division).
P	0B00001E	0	Mix	0	0.0	100.0	1.0	20.0			Controls the wet/dry signal ratio
P	0B00001E	1	Time	0	20.0	4000.0	1.0	500.0		ms	Controls the delay time
P	0B00001E	2	Feedback	0	-100.0	100.0	1.0	20.0			Controls the amount of feedback
P	0B00001E	3	Level	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0B00001E	4	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
P	0B00001E	5	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0B00001F	Digital Delay S	DLY	Delay	This model is a stereo digital delay that produces a pure clean delay sound, clear and accurate. You can use Tap Tempo function to control the delay time by turning on the Sync switch. When the Sync switch is on, turn the Time knob to set a proper tap divide value. The default value is 1/4 (no division).
P	0B00001F	0	Mix	0	0.0	100.0	1.0	20.0			Controls the wet/dry signal ratio
P	0B00001F	1	Time	0	20.0	4000.0	1.0	500.0		ms	Controls the delay time of left channel
P	0B00001F	2	Feedback	0	-100.0	100.0	1.0	20.0			Controls the amount of feedback Time R%: Controls the delay time of right channel (time ratio of left channel)
P	0B00001F	3	Time R%	0	1.0	100.0	0.1	61.8		%	
P	0B00001F	4	Spread	0	-100.0	100.0	1.0	100.0			Controls the effect stereo width
P	0B00001F	5	Level	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0B00001F	6	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
P	0B00001F	7	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0B000020	Tape Delay M	DLY	Delay	Back in the old days, producers and engineers created delay and echo effects using tape machines. That sweet, space- like echo tone is still popular today, especially among psychedelic musicians. This is a mono delay model that captures the characteristics of the sound of a tape echo machine. Just plug in and play, and time flows back! You can use Tap Tempo function to control the delay time by turning on the Sync switch. When the Sync switch is on, turn the Time knob to set a proper tap divide value. The default value is 1/4 (no division).
P	0B000020	0	Mix	0	0.0	100.0	1.0	20.0			Controls the wet/dry signal ratio
P	0B000020	1	Time	0	20.0	4000.0	1.0	500.0		ms	Controls the delay time
P	0B000020	2	Feedback	0	-100.0	100.0	1.0	20.0			Controls the amount of feedback
P	0B000020	3	Wow & Flutter	0	0.0	100.0	1.0	50.0			Controls the delay pitch/ speed variation amount caused by malfunctioning tape/motor
P	0B000020	4	Age	2	0.0	2.0	1.0	0.0	Past|Present|Future		Selects from 3 tone variations
P	0B000020	5	Scrape	0	0.0	100.0	1.0	100.0			Controls the tape scratch amount
P	0B000020	6	Drive	0	0.0	100.0	1.0	0.0			Controls the delay distortion amount
P	0B000020	7	Level	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0B000020	8	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
P	0B000020	9	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0B000021	Tape Delay S	DLY	Delay	Back in the old days, producers and engineers created delay and echo effects using tape machines. That sweet, space- like echo tone is still popular today, especially among psychedelic musicians. This is a stereo delay model that captures the characteristics of the sound of a tape echo machine. Just plug in and play, and time flows back! You can use Tap Tempo function to control the delay time by turning on the Sync switch. When the Sync switch is on, turn the Time knob to set a proper tap divide value. The default value is 1/4 (no division).
P	0B000021	0	Mix	0	0.0	100.0	1.0	20.0			Controls the wet/dry signal ratio
P	0B000021	1	Time	0	20.0	4000.0	1.0	500.0		ms	Controls the delay time of left channel
P	0B000021	2	Feedback	0	-100.0	100.0	1.0	20.0			Controls the amount of feedback Time R%: Controls the delay time of right channel (time ratio of left channel)
P	0B000021	3	Time R%	0	1.0	100.0	0.1	61.8		%	
P	0B000021	4	Spread	0	-100.0	100.0	1.0	100.0			Controls the effect stereo width
P	0B000021	5	Wow & Flutter	0	0.0	100.0	1.0	50.0			Controls the delay pitch/ speed variation amount caused by malfunctioning tape/motor
P	0B000021	6	Age	2	0.0	2.0	1.0	0.0	Past|Present|Future		Selects from 3 tone variations
P	0B000021	7	Scrape	0	0.0	100.0	1.0	100.0			Controls the tape scratch amount
P	0B000021	8	Drive	0	0.0	100.0	1.0	0.0			Controls the delay distortion amount
P	0B000021	9	Level	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0B000021	10	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
P	0B000021	11	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0B000022	Dual Delay	DLY	Delay	This model is a stereo dual delay effect with separated left/right channel signal processing and individual parameter control on both sound channels. You can use Tap Tempo function to control the delay time by turning on the Sync switch. When the Sync switch is on, turn the Time knob to set a proper tap divide value. The default value is 1/4 (no division).
P	0B000022	0	Mix	0	0.0	100.0	1.0	20.0			Controls the wet/dry signal ratio
P	0B000022	1	Time L	0	20.0	4000.0	1.0	500.0		ms	
P	0B000022	2	FB L to L	0	-100.0	100.0	1.0	30.0			
P	0B000022	3	FB L to R	0	-100.0	100.0	1.0	10.0			
P	0B000022	4	Time R	0	20.0	4000.0	1.0	376.0		ms	
P	0B000022	5	FB R to R	0	-100.0	100.0	1.0	40.0			
P	0B000022	6	FB R to L	0	-100.0	100.0	1.0	10.0			
P	0B000022	7	Low Cut	0	100.0	1000.0	1.0	400.0		Hz	
P	0B000022	8	High Cut	0	1000.0	10000.0	1.0	10000.0		Hz	
P	0B000022	9	Level	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0B000022	10	L Sync	3	0.0	1.0	1.0	0.0	Off|On		
P	0B000022	11	R Sync	3	0.0	1.0	1.0	0.0	Off|On		
P	0B000022	12	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0B000023	Ping-Pong	DLY	Delay	This model is a ping-pong delay producing stereo feedback that bounces back and forth between the left and right channels. You can use Tap Tempo function to control the delay time by turning on the Sync switch. When the Sync switch is on, turn the Time knob to set a proper tap divide value. The default value is 1/4 (no division).
P	0B000023	0	Mix	0	0.0	100.0	1.0	20.0			Controls the wet/dry signal ratio
P	0B000023	1	Time	0	20.0	4000.0	1.0	500.0		ms	Controls the delay time of left channel
P	0B000023	2	Feedback	0	-100.0	100.0	1.0	20.0			Controls the amount of feedback Time R%: Controls the delay time of right channel (time ratio of left channel)
P	0B000023	3	Time R%	0	1.0	100.0	0.1	100.0		%	
P	0B000023	4	Spread	0	-100.0	100.0	1.0	100.0			Controls the effect stereo width
P	0B000023	5	Level	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0B000023	6	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
P	0B000023	7	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0B000024	Sweep Delay	DLY	Delay	This delay model has a sweep filter affecting the delay repeats, which creates a unique sweeping delay sound. You can use Tap Tempo function to control the delay time/effect speed by turning on the Sync switch. When the Sync switch is on, turn the Time/ Sweep Rate knob to set a proper tap divide value. The default value is 1/4 (no division).
P	0B000024	0	Mix	0	0.0	100.0	1.0	20.0			Controls the wet/dry signal ratio
P	0B000024	1	Time	0	20.0	4000.0	1.0	500.0		ms	Controls the delay time
P	0B000024	2	Feedback	0	-100.0	100.0	1.0	20.0			Controls the amount of feedback
P	0B000024	3	Sweep Rate	0	0.1	10.0	0.01	1.0		Hz	Controls the sweep filter speed
P	0B000024	4	Sweep Depth	0	0.0	100.0	1.0	50.0			Controls the sweep filter depth
P	0B000024	5	Level	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0B000024	6	Time Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches delay Tap Tempo sync on/off
P	0B000024	7	Rate Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches sweep filter Tap Tempo sync on/off
P	0B000024	8	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0B000025	Tremolo Delay	DLY	Delay	This delay model comes with a unique tremolo that affects only the delay repeats. This is perfect for soundscapes cool and even creepy. You can use Tap Tempo function to control the delay time/effect speed by turning on the Sync switch. When the Sync switch is on, turn the Time/ Trem Rate knob to set a proper tap divide value. The default value is 1/4 (no division).
P	0B000025	0	Mix	0	0.0	100.0	1.0	20.0			Controls the wet/dry signal ratio
P	0B000025	1	Time	0	20.0	4000.0	1.0	500.0		ms	Controls the delay time
P	0B000025	2	Feedback	0	-100.0	100.0	1.0	20.0			Controls the amount of feedback
P	0B000025	3	Trem Rate	0	0.1	10.0	0.01	1.0		Hz	Controls the tremolo speed
P	0B000025	4	Trem Depth	0	0.0	100.0	1.0	50.0			Controls the tremolo depth
P	0B000025	5	Level	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0B000025	6	Time Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches delay Tap Tempo sync on/off
P	0B000025	7	Rate Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches tremolo Tap Tempo sync on/off
P	0B000025	8	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0B000026	Lo-Fi Delay	DLY	Delay	This delay model comes with a bitcrusher that affects only the delay repeats, producing lo-fi'd feedback. You can use Tap Tempo function to control the delay time by turning on the Sync switch. When the Sync switch is on, turn the Time knob to set a proper tap divide value. The default value is 1/4 (no division).
P	0B000026	0	Mix	0	0.0	100.0	1.0	20.0			Controls the wet/dry signal ratio
P	0B000026	1	Time	0	20.0	4000.0	1.0	500.0		ms	Controls the delay time
P	0B000026	2	Feedback	0	-100.0	100.0	1.0	20.0			Controls the amount of feedback
P	0B000026	3	Downsampling	0	0.0	100.0	1.0	20.0			Controls the effect downsampling rate
P	0B000026	4	Bit Reduction	0	0.0	100.0	1.0	20.0			Controls the effect bit depth reducing amount
P	0B000026	5	Level	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0B000026	6	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
P	0B000026	7	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0B000027	Ring Delay	DLY	Delay	This delay model comes with ring modulation that alters only the delay repeats, producing inharmonic feedback. You can use Tap Tempo function to control the delay time by turning on the Sync switch. When the Sync switch is on, turn the Time knob to set a proper tap divide value. The default value is 1/4 (no division).
P	0B000027	0	Mix	0	0.0	100.0	1.0	20.0			Controls the delay wet/dry signal ratio
P	0B000027	1	Time	0	20.0	4000.0	1.0	500.0		ms	Controls the delay time
P	0B000027	2	Feedback	0	-100.0	100.0	1.0	20.0			Controls the amount of feedback
P	0B000027	3	Ring Freq	0	200.0	2000.0	1.0	200.0		Hz	Controls the ring mod frequency
P	0B000027	4	Ring Mix	0	0.0	100.0	1.0	100.0			Controls the ring mod wet/dry signal ratio
P	0B000027	5	Level	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0B000027	6	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
P	0B000027	7	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0B000028	Reverse Delay	DLY	Delay	Kick it on and — !sdrawkcab seog gnihtyrevE This is a delay model that reverses the original sound. It's like we recorded your sound with a tape recorder and then played it backwards. That's where this model goes. You can use Tap Tempo function to control the delay time by turning on the Sync switch. When the Sync switch is on, turn the Time knob to set a proper tap divide value. The default value is 1/4 (no division).
P	0B000028	0	Mix	0	0.0	100.0	1.0	20.0			Controls the wet/dry signal ratio
P	0B000028	1	Time	0	20.0	4000.0	1.0	500.0		ms	Controls the delay time
P	0B000028	2	Feedback	0	-100.0	100.0	1.0	20.0			Controls the amount of feedback
P	0B000028	3	Level	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0B000028	4	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
P	0B000028	5	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0B000029	Vintage Rack	DLY	Delay	This delay model captures the sound of a vintage 1980's rack-mount delay machine with slightly sample-reduced feedback. Rack delay was the thing back then. Every rad rocker had one. You can use Tap Tempo function to control the delay time by turning on the Sync switch. When the Sync switch is on, turn the Time knob to set a proper tap divide value. The default value is 1/4 (no division).
P	0B000029	0	Mix	0	0.0	100.0	1.0	20.0			Controls the wet/dry signal ratio
P	0B000029	1	Time	0	20.0	4000.0	1.0	500.0		ms	Controls the delay time
P	0B000029	2	Feedback	0	-100.0	100.0	1.0	20.0			Controls the amount of feedback
P	0B000029	3	Mod	0	0.0	100.0	1.0	50.0			Controls the effect modulation amount
P	0B000029	4	Tone	0	0.0	100.0	1.0	50.0			Controls the effect tone
P	0B000029	5	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
P	0B000029	6	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0B00002A	Ambience 1	DLY	Delay	This model is a multi-tap delay that brings you expanded sound spaciousness. 1, 2 stands for different tonal variations. You can use Tap Tempo function to control the delay time by turning on the Sync switch. When the Sync switch is on, turn the Time knob to set a proper tap divide value. The default value is 1/4 (no division).
P	0B00002A	0	Mix	0	0.0	100.0	1.0	30.0			Controls the wet/dry signal ratio
P	0B00002A	1	Time	0	20.0	4000.0	1.0	500.0		ms	Controls the delay time
P	0B00002A	2	Feedback	0	0.0	100.0	1.0	50.0			Controls the amount of feedback
P	0B00002A	3	Level	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0B00002A	4	Mod	0	0.0	100.0	1.0	100.0			Controls the effect modulation amount
P	0B00002A	5	Tone	0	0.0	100.0	1.0	50.0			Controls the effect tone
P	0B00002A	6	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
P	0B00002A	7	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0B00002C	2290 Mod	DLY	Delay	This model is based on the delay sound of the legendary TC Electronic?2290 Dynamic Digital Delay + Effects Controls Processor* rack mount effect unit, which is widely used among countless musicians and studio producers. You can use Tap Tempo function to control the delay time by turning on the Sync switch. When the Sync switch is on, turn the Time knob to set a proper tap divide value. The default value is 1/4 (no division).
P	0B00002C	0	Mix	0	0.0	100.0	1.0	20.0			Controls the wet/dry signal ratio
P	0B00002C	1	Time	0	20.0	4000.0	1.0	500.0		ms	Controls the delay time
P	0B00002C	2	Feedback	0	-100.0	100.0	1.0	20.0			Controls the amount of feedback
P	0B00002C	3	Mod Rate	0	0.1	10.0	0.01	1.0		Hz	Controls the delay modulation speed
P	0B00002C	4	Mod Depth	0	0.0	100.0	1.0	50.0			Controls the delay modulation depth
P	0B00002C	5	Phase Reverse	2	0.0	3.0	1.0	2.0	None|Left|Right|Both		Switches delay phase reversing on/off on each channel
P	0B00002C	6	Low Cut	2	0.0	3.0	1.0	0.0	Off|100Hz|200Hz|400Hz		
P	0B00002C	7	High Cut	2	0.0	3.0	1.0	0.0	33kHz|8kHz|4kHz|2kHz		
P	0B00002C	8	Level	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0B00002C	9	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
P	0B00002C	10	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0B00002D	2290 Ducker	DLY	Delay	A ducking delay reduces delay effect level when you pluck the string hard. This model is a ducking delay based on the delay sound of the legendary TC Electronic?2290 Dynamic Digital Delay + Effects Controls Processor* rack mount effect unit, which is widely used among countless musicians and studio producers. You can use Tap Tempo function to control the delay time by turning on the Sync switch. When the Sync switch is on, turn the Time knob to set a proper tap divide value. The default value is 1/4 (no division).
P	0B00002D	0	Mix	0	0.0	100.0	1.0	50.0			Controls the wet/dry signal ratio
P	0B00002D	1	Time	0	20.0	4000.0	1.0	500.0		ms	Controls the delay time
P	0B00002D	2	Feedback	0	-100.0	100.0	1.0	30.0			Controls the amount of feedback
P	0B00002D	3	Attenuate	0	0.0	40.0	1.0	20.0		dB	Controls the delay signal attenuate amount
P	0B00002D	4	Sens	0	0.0	100.0	1.0	30.0			Controls the ducking sensitivity
P	0B00002D	5	Release	0	1.0	100.0	1.0	10.0		ms	Controls how fast the delay signal goes back to normal
P	0B00002D	6	Phase Reverse	2	0.0	3.0	1.0	2.0	None|Left|Right|Both		Switches delay phase reversing on/off on each channel
P	0B00002D	7	Low Cut	2	0.0	3.0	1.0	0.0	Off|100Hz|200Hz|400Hz		
P	0B00002D	8	High Cut	2	0.0	3.0	1.0	0.0	33kHz|8kHz|4kHz|2kHz		
P	0B00002D	9	Level	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0B00002D	10	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
P	0B00002D	11	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0B00002E	Ambience 2	DLY	Delay	This model is a multi-tap delay that brings you expanded sound spaciousness. 1, 2 stands for different tonal variations. You can use Tap Tempo function to control the delay time by turning on the Sync switch. When the Sync switch is on, turn the Time knob to set a proper tap divide value. The default value is 1/4 (no division).
P	0B00002E	0	Mix	0	0.0	100.0	1.0	30.0			Controls the wet/dry signal ratio
P	0B00002E	1	Time	0	20.0	4000.0	1.0	500.0		ms	Controls the delay time
P	0B00002E	2	Feedback	0	0.0	100.0	1.0	50.0			Controls the amount of feedback
P	0B00002E	3	Level	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0B00002E	4	Mod	0	0.0	100.0	1.0	100.0			Controls the effect modulation amount
P	0B00002E	5	Tone	0	0.0	100.0	1.0	50.0			Controls the effect tone
P	0B00002E	6	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
P	0B00002E	7	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0B00002F	Infidelay 1	DLY	Delay	This model is a complex delay features 4 delay lines and a feedback matrix, generating an ethereal, shimmering delay effect. 1, 2 stands for different tonal variations. You can use Tap Tempo function to control the delay time by turning on the Sync switch. When the Sync switch is on, turn the Time knob to set a proper tap divide value. The default value is: Time 1=1/4 (no division), Time 2=1/8, Time 3=1/8D, Time 4=1/4D.
P	0B00002F	0	Mix	0	0.0	100.0	1.0	30.0			Controls the wet/dry signal ratio
P	0B00002F	1	Output	0	0.0	100.0	1.0	50.0			Controls the overall output
P	0B00002F	2	Feedback	0	0.0	100.0	1.0	50.0			Controls the amount of feedback
P	0B00002F	3	Time 1	0	20.0	4000.0	1.0	500.0		ms	
P	0B00002F	4	Level 1	0	0.0	100.0	1.0	100.0			
P	0B00002F	5	Pan 1	0	-100.0	100.0	1.0	-50.0			
P	0B00002F	6	Time 2	0	20.0	4000.0	1.0	250.0		ms	
P	0B00002F	7	Level 2	0	0.0	100.0	1.0	100.0			
P	0B00002F	8	Pan 2	0	-100.0	100.0	1.0	50.0			
P	0B00002F	9	Time 3	0	20.0	4000.0	1.0	375.0		ms	
P	0B00002F	10	Level 3	0	0.0	100.0	1.0	100.0			
P	0B00002F	11	Pan 3	0	-100.0	100.0	1.0	-100.0			
P	0B00002F	12	Time 4	0	20.0	4000.0	1.0	750.0		ms	
P	0B00002F	13	Level 4	0	0.0	100.0	1.0	100.0			
P	0B00002F	14	Pan 4	0	-100.0	100.0	1.0	100.0			
P	0B00002F	15	Mod	0	0.0	100.0	1.0	50.0			Controls the effect modulation amount
P	0B00002F	16	Tone	0	0.0	100.0	1.0	50.0			Controls the effect tone
P	0B00002F	17	Time 1 Sync	3	0.0	1.0	1.0	0.0	Off|On		
P	0B00002F	18	Time 2 Sync	3	0.0	1.0	1.0	0.0	Off|On		
P	0B00002F	19	Time 3 Sync	3	0.0	1.0	1.0	0.0	Off|On		
P	0B00002F	20	Time 4 Sync	3	0.0	1.0	1.0	0.0	Off|On		
P	0B00002F	21	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0B000030	Infidelay 2	DLY	Delay	This model is a complex delay features 4 delay lines and a feedback matrix, generating an ethereal, shimmering delay effect. 1, 2 stands for different tonal variations. You can use Tap Tempo function to control the delay time by turning on the Sync switch. When the Sync switch is on, turn the Time knob to set a proper tap divide value. The default value is: Time 1=1/4 (no division), Time 2=1/8, Time 3=1/8D, Time 4=1/4D.
P	0B000030	0	Mix	0	0.0	100.0	1.0	30.0			Controls the wet/dry signal ratio
P	0B000030	1	Output	0	0.0	100.0	1.0	50.0			Controls the overall output
P	0B000030	2	Feedback	0	0.0	100.0	1.0	50.0			Controls the amount of feedback
P	0B000030	3	Time 1	0	20.0	4000.0	1.0	500.0		ms	
P	0B000030	4	Level 1	0	0.0	100.0	1.0	100.0			
P	0B000030	5	Pan 1	0	-100.0	100.0	1.0	-50.0			
P	0B000030	6	Time 2	0	20.0	4000.0	1.0	250.0		ms	
P	0B000030	7	Level 2	0	0.0	100.0	1.0	100.0			
P	0B000030	8	Pan 2	0	-100.0	100.0	1.0	50.0			
P	0B000030	9	Time 3	0	20.0	4000.0	1.0	375.0		ms	
P	0B000030	10	Level 3	0	0.0	100.0	1.0	100.0			
P	0B000030	11	Pan 3	0	-100.0	100.0	1.0	-100.0			
P	0B000030	12	Time 4	0	20.0	4000.0	1.0	750.0		ms	
P	0B000030	13	Level 4	0	0.0	100.0	1.0	100.0			
P	0B000030	14	Pan 4	0	-100.0	100.0	1.0	100.0			
P	0B000030	15	Mod	0	0.0	100.0	1.0	50.0			Controls the effect modulation amount
P	0B000030	16	Tone	0	0.0	100.0	1.0	50.0			Controls the effect tone
P	0B000030	17	Time 1 Sync	3	0.0	1.0	1.0	0.0	Off|On		
P	0B000030	18	Time 2 Sync	3	0.0	1.0	1.0	0.0	Off|On		
P	0B000030	19	Time 3 Sync	3	0.0	1.0	1.0	0.0	Off|On		
P	0B000030	20	Time 4 Sync	3	0.0	1.0	1.0	0.0	Off|On		
P	0B000030	21	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0B000031	Multitap Echo	DLY	Delay	This is a multitap delay recreating the sound characteristics of a multi-head tape echo unit. You can use Tap Tempo function to control the delay time by turning on the Sync switch. When the Sync switch is on, turn the Time knob to set a proper tap divide value. The default value is 1/4 (no division).
P	0B000031	0	Mix	0	0.0	100.0	1.0	30.0			Controls the wet/dry signal ratio
P	0B000031	1	Time	0	20.0	4000.0	1.0	330.0		ms	Controls the delay time
P	0B000031	2	Feedback	0	0.0	100.0	1.0	30.0			Controls the amount of feedback
P	0B000031	3	Tone	0	0.0	100.0	1.0	50.0			Controls the effect tone
P	0B000031	4	Mode	0	1.0	12.0	1.0	1.0			Selects a tape head mode
P	0B000031	5	Mod	0	0.0	100.0	1.0	20.0			Controls the effect modulation amount
P	0B000031	6	Gain	0	0.0	100.0	1.0	10.0			Controls the effect gain amount
P	0B000031	7	Level	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0B000031	8	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
P	0B000031	9	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0B000032	Glitch Delay	DLY	Delay	This delay creates unique, random glitch-y feedback like a skipping CD player, which is great for ambient/ expreimental musicians. You can use Tap Tempo function to control the delay time by turning on the Sync switch. When the Sync switch is on, turn the Time knob to set a proper tap divide value. The default value is 1/4 (no division).
P	0B000032	0	Mix	0	0.0	100.0	1.0	30.0			Controls the wet/dry signal ratio
P	0B000032	1	Time	0	20.0	4000.0	1.0	500.0		ms	Controls the delay time
P	0B000032	2	Feedback	0	0.0	100.0	1.0	20.0			Controls the amount of feedback
P	0B000032	3	Latch	0	0.0	100.0	1.0	50.0			Controls glitching length; 0=no glitch
P	0B000032	4	Cut	0	0.0	100.0	1.0	100.0			Controls glitching speed; 0=no glitch
P	0B000032	5	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
P	0B000032	6	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0B000033	Icy Delay	DLY	Delay	This is a special delay effect that combining normal feedback with pitch shifted slices. You can use Tap Tempo function to control the delay time by turning on the Sync switch. When the Sync switch is on, turn the Time knob to set a proper tap divide value. The default value is 1/4 (no division).
P	0B000033	0	Mix	0	0.0	100.0	1.0	50.0			Controls the wet/dry signal ratio
P	0B000033	1	Time	0	20.0	4000.0	1.0	500.0		ms	Controls the delay time
P	0B000033	2	Feedback	0	0.0	100.0	1.0	30.0			Controls the amount of feedback
P	0B000033	3	Tone	0	0.0	100.0	1.0	50.0			Controls the effect tone
P	0B000033	4	Mod	0	0.0	100.0	1.0	30.0			Controls the effect modulation amount
P	0B000033	5	Pitch	0	0.0	30.0	1.0	28.0			Selects pitch shifting interval of the slices
P	0B000033	6	Slice	0	0.0	2.0	1.0	2.0			Choose audio signal slicing length
P	0B000033	7	Direction	0	-100.0	100.0	1.0	-100.0			Controls audio slice playback direction
P	0B000033	8	Blend	0	0.0	100.0	1.0	40.0			Controls the ratio between normal/ pitch shifted feedback
P	0B000033	9	Smooth	0	0.0	100.0	1.0	0.0			Controls the feedback attack
P	0B000033	10	Level	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0B000033	11	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
P	0B000033	12	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0B000034	Bloodless Delay	DLY	Delay	This is a special delay effect creates dreamy, pitch shifted audio slices that spreading in L/R channels. You can use Tap Tempo function to control the delay time by turning on the Sync switch. When the Sync switch is on, turn the Time knob to set a proper tap divide value. The default value is 1/4 (no division).
P	0B000034	0	Mix	0	0.0	100.0	1.0	50.0			Controls the wet/dry signal ratio
P	0B000034	1	Time	0	80.0	4000.0	1.0	1000.0		ms	Controls the delay time
P	0B000034	2	Feedback	0	0.0	100.0	1.0	50.0			Controls the amount of feedback
P	0B000034	3	Pitch 1	0	0.0	30.0	1.0	28.0			
P	0B000034	4	Slice 1	0	0.0	3.0	1.0	1.0			
P	0B000034	5	Direction 1	0	-100.0	100.0	1.0	-100.0			
P	0B000034	6	Pitch 2	0	0.0	30.0	1.0	28.0			
P	0B000034	7	Slice 2	0	0.0	3.0	1.0	3.0			
P	0B000034	8	Direction 2	0	-100.0	100.0	1.0	-100.0			
P	0B000034	9	Crossfeed	0	0.0	100.0	1.0	100.0			Controls slice 1/2 (L/R) crossfeed amount
P	0B000034	10	Level	0	0.0	100.0	1.0	50.0			Controls the effect output
P	0B000034	11	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
P	0B000034	12	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed RVB
E	0B000035	Digital Delay HQ	DLY	Delay	Hotone's next-gen effect algorithms! Leading a qualitative leap in both hearing and playing. The Digital Delay HQ is based on the delay sound of a popular 11-mode digital reverb/delay pedal. The latest generation of modeling technology provides this model with a more realistic and high- quality sound. You can use Tap Tempo function to control the delay time by turning on the Sync switch. When the Sync switch is on, turn the Time knob to set a proper tap divide value. The default value is 1/4 (no division).
P	0B000035	0	Mix	0	0.0	100.0	1.0	20.0			Controls the wet/dry signal ratio
P	0B000035	1	Time	0	20.0	4000.0	1.0	500.0		ms	Controls the delay time of left channel
P	0B000035	2	Feedback	0	0.0	100.0	1.0	50.0			Controls the amount of feedback
P	0B000035	3	Sync	3	0.0	1.0	1.0	0.0	Off|On		Switches Tap Tempo sync on/off
P	0B000035	4	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0C00000B	Studio	RVB	Reverb	This reverb model recreates the spaciousness of a recording studio.
P	0C00000B	0	Mix	0	0.0	100.0	1.0	25.0			Controls the wet/dry signal ratio
P	0C00000B	1	Pre Delay	0	0.0	300.0	1.0	0.0		ms	Controls the amount of time between the dry signal and the audible onset of early reflections and the reverb tail?Decay: Controls the duration of reverb time
P	0C00000B	2	Decay	0	0.0	100.0	1.0	50.0			
P	0C00000B	3	Low Damp	0	0.0	100.0	1.0	50.0			
P	0C00000B	4	Hi Damp	0	0.0	100.0	1.0	50.0			
P	0C00000B	5	Mod	0	0.0	100.0	1.0	50.0			Controls the effect modulation amount
P	0C00000B	6	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0C00000C	Club	RVB	Reverb	This reverb model recreates the spaciousness of a club.
P	0C00000C	0	Mix	0	0.0	100.0	1.0	25.0			Controls the wet/dry signal ratio
P	0C00000C	1	Pre Delay	0	0.0	300.0	1.0	0.0		ms	Controls the amount of time between the dry signal and the audible onset of early reflections and the reverb tail?Decay: Controls the duration of reverb time
P	0C00000C	2	Decay	0	0.0	100.0	1.0	70.0			
P	0C00000C	3	Low Damp	0	0.0	100.0	1.0	50.0			
P	0C00000C	4	Hi Damp	0	0.0	100.0	1.0	50.0			
P	0C00000C	5	Mod	0	0.0	100.0	1.0	50.0			Controls the effect modulation amount
P	0C00000C	6	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0C00000D	Concert	RVB	Reverb	This reverb model recreates the spaciousness of a concert hall.
P	0C00000D	0	Mix	0	0.0	100.0	1.0	25.0			Controls the wet/dry signal ratio
P	0C00000D	1	Pre Delay	0	0.0	300.0	1.0	100.0		ms	Controls the amount of time between the dry signal and the audible onset of early reflections and the reverb tail?Decay: Controls the duration of reverb time
P	0C00000D	2	Decay	0	0.0	100.0	1.0	50.0			
P	0C00000D	3	Low Damp	0	0.0	100.0	1.0	50.0			
P	0C00000D	4	Hi Damp	0	0.0	100.0	1.0	50.0			
P	0C00000D	5	Mod	0	0.0	100.0	1.0	50.0			Controls the effect modulation amount
P	0C00000D	6	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0C00000E	Arena	RVB	Reverb	This reverb model recreates the spaciousness of a live arena.
P	0C00000E	0	Mix	0	0.0	100.0	1.0	25.0			Controls the wet/dry signal ratio
P	0C00000E	1	Pre Delay	0	0.0	300.0	1.0	100.0		ms	Controls the amount of time between the dry signal and the audible onset of early reflections and the reverb tail?Decay: Controls the duration of reverb time
P	0C00000E	2	Decay	0	0.0	100.0	1.0	70.0			
P	0C00000E	3	Low Damp	0	0.0	100.0	1.0	50.0			
P	0C00000E	4	Hi Damp	0	0.0	100.0	1.0	50.0			
P	0C00000E	5	Mod	0	0.0	100.0	1.0	50.0			Controls the effect modulation amount
P	0C00000E	6	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0C00000F	Small Plate	RVB	Reverb	This reverb model simulates a small plate reverberator.
P	0C00000F	0	Mix	0	0.0	100.0	1.0	25.0			Controls the wet/dry signal ratio
P	0C00000F	1	Pre Delay	0	0.0	300.0	1.0	0.0		ms	Controls the amount of time between the dry signal and the audible onset of early reflections and the reverb tail?Decay: Controls the duration of reverb time
P	0C00000F	2	Decay	0	0.0	100.0	1.0	50.0			
P	0C00000F	3	Low Damp	0	0.0	100.0	1.0	50.0			
P	0C00000F	4	Hi Damp	0	0.0	100.0	1.0	50.0			
P	0C00000F	5	Mod	0	0.0	100.0	1.0	50.0			Controls the effect modulation amount
P	0C00000F	6	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0C000010	Large Plate	RVB	Reverb	This reverb model simulates a large plate reverberator.
P	0C000010	0	Mix	0	0.0	100.0	1.0	25.0			Controls the wet/dry signal ratio
P	0C000010	1	Pre Delay	0	0.0	300.0	1.0	0.0		ms	Controls the amount of time between the dry signal and the audible onset of early reflections and the reverb tail?Decay: Controls the duration of reverb time
P	0C000010	2	Decay	0	0.0	100.0	1.0	70.0			
P	0C000010	3	Low Damp	0	0.0	100.0	1.0	50.0			
P	0C000010	4	Hi Damp	0	0.0	100.0	1.0	50.0			
P	0C000010	5	Mod	0	0.0	100.0	1.0	50.0			Controls the effect modulation amount
P	0C000010	6	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0C000011	Combo Spring	RVB	Reverb	This reverb model simulates the solid state spring reverb module coming from a combo amp.
P	0C000011	0	Mix	0	0.0	100.0	1.0	25.0			Controls the wet/dry signal ratio
P	0C000011	1	Pre Delay	0	0.0	300.0	1.0	0.0		ms	Controls the amount of time between the dry signal and the audible onset of early reflections and the reverb tail?Decay: Controls the duration of reverb time
P	0C000011	2	Decay	0	0.0	100.0	1.0	50.0			
P	0C000011	3	Low Damp	0	0.0	100.0	1.0	50.0			
P	0C000011	4	Hi Damp	0	0.0	100.0	1.0	50.0			
P	0C000011	5	Mod	0	0.0	100.0	1.0	50.0			Controls the effect modulation amount
P	0C000011	6	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0C000012	Tube Spring	RVB	Reverb	This reverb model simulates the sound coming from a vintage tube driven spring reverb unit.
P	0C000012	0	Mix	0	0.0	100.0	1.0	25.0			Controls the wet/dry signal ratio
P	0C000012	1	Pre Delay	0	0.0	300.0	1.0	0.0		ms	Controls the amount of time between the dry signal and the audible onset of early reflections and the reverb tail?Decay: Controls the duration of reverb time
P	0C000012	2	Decay	0	0.0	100.0	1.0	50.0			
P	0C000012	3	Low Damp	0	0.0	100.0	1.0	50.0			
P	0C000012	4	Hi Damp	0	0.0	100.0	1.0	50.0			
P	0C000012	5	Mod	0	0.0	100.0	1.0	50.0			Controls the effect modulation amount
P	0C000012	6	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0C000013	Shimmer 1	RVB	Reverb	This reverb model creates a lush, shimmering reverb sound. 1,2 stands for different sound variations.
P	0C000013	0	Mix	0	0.0	100.0	1.0	25.0			Controls the wet/dry signal ratio
P	0C000013	1	Pre Delay	0	0.0	300.0	1.0	0.0		ms	Controls the amount of time between the dry signal and the audible onset of early reflections and the reverb tail?Decay: Controls the duration of reverb time
P	0C000013	2	Decay	0	0.0	100.0	1.0	70.0			
P	0C000013	3	Low Damp	0	0.0	100.0	1.0	0.0			
P	0C000013	4	Hi Damp	0	0.0	100.0	1.0	0.0			
P	0C000013	5	Mod	0	0.0	100.0	1.0	100.0			Controls the effect modulation amount
P	0C000013	6	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0C000014	Shimmer 2	RVB	Reverb	This reverb model creates a lush, shimmering reverb sound. 1,2 stands for different sound variations.
P	0C000014	0	Mix	0	0.0	100.0	1.0	25.0			Controls the wet/dry signal ratio
P	0C000014	1	Pre Delay	0	0.0	300.0	1.0	0.0		ms	Controls the amount of time between the dry signal and the audible onset of early reflections and the reverb tail?Decay: Controls the duration of reverb time
P	0C000014	2	Decay	0	0.0	100.0	1.0	70.0			
P	0C000014	3	Low Damp	0	0.0	100.0	1.0	50.0			
P	0C000014	4	Hi Damp	0	0.0	100.0	1.0	50.0			
P	0C000014	5	Mod	0	0.0	100.0	1.0	100.0			Controls the effect modulation amount
P	0C000014	6	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0C000015	Cloud	RVB	Reverb	This reverb model creates a huge, thick reverb effect like curly clouds in the sky.
P	0C000015	0	Mix	0	0.0	100.0	1.0	25.0			Controls the wet/dry signal ratio
P	0C000015	1	Pre Delay	0	0.0	300.0	1.0	100.0		ms	Controls the amount of time between the dry signal and the audible onset of early reflections and the reverb tail?Decay: Controls the duration of reverb time
P	0C000015	2	Decay	0	0.0	100.0	1.0	90.0			
P	0C000015	3	Low Damp	0	0.0	100.0	1.0	0.0			
P	0C000015	4	Hi Damp	0	0.0	100.0	1.0	0.0			
P	0C000015	5	Mod	0	0.0	100.0	1.0	100.0			Controls the effect modulation amount
P	0C000015	6	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0C000016	140 Plate HQ	RVB	Reverb	Hotone's next-gen effect algorithms! Leading a qualitative leap in both hearing and playing. This reverb model simulates the sound characteristics of the vintage EMT? 140 plate Reverberator. The latest generation of modeling technology provides this model with a more realistic and high- quality sound.
P	0C000016	0	Mix	0	0.0	100.0	1.0	25.0			Controls the wet/dry signal ratio
P	0C000016	1	Pre Delay	0	0.0	300.0	1.0	0.0		ms	Controls the amount of time between the dry signal and the audible onset of early reflections and the reverb tail?Decay: Controls the duration of reverb time
P	0C000016	2	Decay	0	0.0	100.0	1.0	50.0			
P	0C000016	3	Low Damp	0	0.0	100.0	1.0	50.0			
P	0C000016	4	Hi Damp	0	0.0	100.0	1.0	50.0			
P	0C000016	5	Mod	0	0.0	100.0	1.0	50.0			Controls the effect modulation amount
P	0C000016	6	Mode	0	0.0	4.0	1.0	0.0			Selects from different models: -A/B/C/D: 4 different plate models, with different frequency characteristics -Transparent: The sound that the frequency characteristics of the plate were removed
P	0C000016	7	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0C000017	Silver Linings	RVB	Reverb	This reverb model creates a huge, lush reverb effect like silver linings of clouds in the sky.
P	0C000017	0	Mix	0	0.0	100.0	1.0	25.0			Controls the wet/dry signal ratio
P	0C000017	1	Pre Delay	0	0.0	300.0	1.0	20.0		ms	Controls the amount of time between the dry signal and the audible onset of early reflections and the reverb tail
P	0C000017	2	Decay	0	0.0	100.0	1.0	75.0			Controls the duration of reverb time
P	0C000017	3	Low Damp	0	0.0	100.0	1.0	0.0			
P	0C000017	4	Hi Damp	0	0.0	100.0	1.0	0.0			
P	0C000017	5	Mod	0	0.0	100.0	1.0	30.0			Controls the effect modulation amount
P	0C000017	6	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed
E	0C000018	Velvet Verb HQ	RVB	Reverb	Hotone's next-gen effect algorithms! Leading a qualitative leap in both hearing and playing. This reverb model produces a clean, smooth reverb effect akin to the finest velvet silk in existence. The latest generation of modeling technology provides this model with a more high- quality sound.
P	0C000018	0	Mix	0	0.0	100.0	1.0	25.0			Controls the wet/dry signal ratio
P	0C000018	1	Decay	0	0.0	100.0	1.0	50.0			Controls the duration of reverb time
P	0C000018	2	Early Ref	0	0.0	100.0	1.0	50.0			
P	0C000018	3	Late Ref	0	0.0	100.0	1.0	50.0			
P	0C000018	4	Hi Damp	0	0.0	100.0	1.0	0.0			Dampens the effect high frequency amount
P	0C000018	5	Low Pass	0	20.0	20000.0	1.0	20000.0		Hz	
P	0C000018	6	Hi Pass	0	20.0	500.0	1.0	20.0		Hz	
P	0C000018	7	Mod Depth	0	0.0	100.0	1.0	30.0			Controls the effect modulation depth
P	0C000018	8	Mod Rate	0	0.0	100.0	1.0	20.0			Controls the effect modulation speed
P	0C000018	9	Trail	3	0.0	1.0	1.0	0.0	Off|On		Switched effect trail on/off when the effect is bypassed FX SND
E	0E000000	Pitch Correction	FREQ	Vocal	
P	0E000000	0	Correction	0	0.0	100.0	1.0	50.0			
E	0E000001	AT-Tune	FREQ	Vocal	
P	0E000001	0	Humanize	0	0.0	100.0	1.0	20.0			
P	0E000001	1	Shift	0	-12.0	12.0	1.0	0.0			
P	0E000001	2	Key	0	0.0	12.0	1.0	0.0			
P	0E000001	3	Scale	0	0.0	6.0	1.0	0.0			
E	0E000002	Vocal Harmony	FREQ	Vocal	
P	0E000002	0	Master	0	0.0	100.0	1.0	50.0			
P	0E000002	1	Key	2	0.0	11.0	1.0	0.0	C|C#|D|D#|E|F|F#|G|G#|A|A#|B		
P	0E000002	2	Interval 1	2	-7.0	7.0	1.0	3.0			
P	0E000002	3	Level 1	0	0.0	100.0	1.0	50.0			
P	0E000002	4	Pan 1	0	-100.0	100.0	1.0	0.0			
P	0E000002	5	Low 1	0	-100.0	100.0	1.0	0.0			
P	0E000002	6	High 1	0	-100.0	100.0	1.0	0.0			
P	0E000002	7	Interval 2	2	-7.0	7.0	1.0	5.0			
P	0E000002	8	Level 2	0	0.0	100.0	1.0	50.0			
P	0E000002	9	Pan 2	0	-100.0	100.0	1.0	0.0			
P	0E000002	10	Low 2	0	-100.0	100.0	1.0	0.0			
P	0E000002	11	High 2	0	-100.0	100.0	1.0	0.0			
P	0E000002	12	Mode	2	0.0	7.0	1.0	0.0	Major|Minor|H. Minor|Dorian|Phrygian|Lydian|Mixolydian|Locrian		
E	0F000000	Sound Clone 1	CLONE	Sound Clone	
P	0F000000	0	Gain	0	0.0	100.0	1.0	50.0			
P	0F000000	1	Volume	0	0.0	100.0	1.0	50.0			
P	0F000000	2	Bass	0	0.0	100.0	1.0	50.0			
P	0F000000	3	Middle	0	0.0	100.0	1.0	50.0			
P	0F000000	4	Treble	0	0.0	100.0	1.0	50.0			
E	0F000001	Sound Clone 2	CLONE	Sound Clone	
P	0F000001	0	Gain	0	0.0	100.0	1.0	50.0			
P	0F000001	1	Volume	0	0.0	100.0	1.0	50.0			
P	0F000001	2	Bass	0	0.0	100.0	1.0	50.0			
P	0F000001	3	Middle	0	0.0	100.0	1.0	50.0			
P	0F000001	4	Treble	0	0.0	100.0	1.0	50.0			
E	0F000002	Sound Clone 3	CLONE	Sound Clone	
P	0F000002	0	Gain	0	0.0	100.0	1.0	50.0			
P	0F000002	1	Volume	0	0.0	100.0	1.0	50.0			
P	0F000002	2	Bass	0	0.0	100.0	1.0	50.0			
P	0F000002	3	Middle	0	0.0	100.0	1.0	50.0			
P	0F000002	4	Treble	0	0.0	100.0	1.0	50.0			
E	0F000003	Sound Clone 4	CLONE	Sound Clone	
P	0F000003	0	Gain	0	0.0	100.0	1.0	50.0			
P	0F000003	1	Volume	0	0.0	100.0	1.0	50.0			
P	0F000003	2	Bass	0	0.0	100.0	1.0	50.0			
P	0F000003	3	Middle	0	0.0	100.0	1.0	50.0			
P	0F000003	4	Treble	0	0.0	100.0	1.0	50.0			
E	0F000004	Sound Clone 5	CLONE	Sound Clone	
P	0F000004	0	Gain	0	0.0	100.0	1.0	50.0			
P	0F000004	1	Volume	0	0.0	100.0	1.0	50.0			
P	0F000004	2	Bass	0	0.0	100.0	1.0	50.0			
P	0F000004	3	Middle	0	0.0	100.0	1.0	50.0			
P	0F000004	4	Treble	0	0.0	100.0	1.0	50.0			
E	0F000005	Sound Clone 6	CLONE	Sound Clone	
P	0F000005	0	Gain	0	0.0	100.0	1.0	50.0			
P	0F000005	1	Volume	0	0.0	100.0	1.0	50.0			
P	0F000005	2	Bass	0	0.0	100.0	1.0	50.0			
P	0F000005	3	Middle	0	0.0	100.0	1.0	50.0			
P	0F000005	4	Treble	0	0.0	100.0	1.0	50.0			
E	0F000006	Sound Clone 7	CLONE	Sound Clone	
P	0F000006	0	Gain	0	0.0	100.0	1.0	50.0			
P	0F000006	1	Volume	0	0.0	100.0	1.0	50.0			
P	0F000006	2	Bass	0	0.0	100.0	1.0	50.0			
P	0F000006	3	Middle	0	0.0	100.0	1.0	50.0			
P	0F000006	4	Treble	0	0.0	100.0	1.0	50.0			
E	0F000007	Sound Clone 8	CLONE	Sound Clone	
P	0F000007	0	Gain	0	0.0	100.0	1.0	50.0			
P	0F000007	1	Volume	0	0.0	100.0	1.0	50.0			
P	0F000007	2	Bass	0	0.0	100.0	1.0	50.0			
P	0F000007	3	Middle	0	0.0	100.0	1.0	50.0			
P	0F000007	4	Treble	0	0.0	100.0	1.0	50.0			
E	0F000008	Sound Clone 9	CLONE	Sound Clone	
P	0F000008	0	Gain	0	0.0	100.0	1.0	50.0			
P	0F000008	1	Volume	0	0.0	100.0	1.0	50.0			
P	0F000008	2	Bass	0	0.0	100.0	1.0	50.0			
P	0F000008	3	Middle	0	0.0	100.0	1.0	50.0			
P	0F000008	4	Treble	0	0.0	100.0	1.0	50.0			
E	0F000009	Sound Clone 10	CLONE	Sound Clone	
P	0F000009	0	Gain	0	0.0	100.0	1.0	50.0			
P	0F000009	1	Volume	0	0.0	100.0	1.0	50.0			
P	0F000009	2	Bass	0	0.0	100.0	1.0	50.0			
P	0F000009	3	Middle	0	0.0	100.0	1.0	50.0			
P	0F000009	4	Treble	0	0.0	100.0	1.0	50.0			
E	0F00000A	Sound Clone 11	CLONE	Sound Clone	
P	0F00000A	0	Gain	0	0.0	100.0	1.0	50.0			
P	0F00000A	1	Volume	0	0.0	100.0	1.0	50.0			
P	0F00000A	2	Bass	0	0.0	100.0	1.0	50.0			
P	0F00000A	3	Middle	0	0.0	100.0	1.0	50.0			
P	0F00000A	4	Treble	0	0.0	100.0	1.0	50.0			
E	0F00000B	Sound Clone 12	CLONE	Sound Clone	
P	0F00000B	0	Gain	0	0.0	100.0	1.0	50.0			
P	0F00000B	1	Volume	0	0.0	100.0	1.0	50.0			
P	0F00000B	2	Bass	0	0.0	100.0	1.0	50.0			
P	0F00000B	3	Middle	0	0.0	100.0	1.0	50.0			
P	0F00000B	4	Treble	0	0.0	100.0	1.0	50.0			
E	0F00000C	Sound Clone 13	CLONE	Sound Clone	
P	0F00000C	0	Gain	0	0.0	100.0	1.0	50.0			
P	0F00000C	1	Volume	0	0.0	100.0	1.0	50.0			
P	0F00000C	2	Bass	0	0.0	100.0	1.0	50.0			
P	0F00000C	3	Middle	0	0.0	100.0	1.0	50.0			
P	0F00000C	4	Treble	0	0.0	100.0	1.0	50.0			
E	0F00000D	Sound Clone 14	CLONE	Sound Clone	
P	0F00000D	0	Gain	0	0.0	100.0	1.0	50.0			
P	0F00000D	1	Volume	0	0.0	100.0	1.0	50.0			
P	0F00000D	2	Bass	0	0.0	100.0	1.0	50.0			
P	0F00000D	3	Middle	0	0.0	100.0	1.0	50.0			
P	0F00000D	4	Treble	0	0.0	100.0	1.0	50.0			
E	0F00000E	Sound Clone 15	CLONE	Sound Clone	
P	0F00000E	0	Gain	0	0.0	100.0	1.0	50.0			
P	0F00000E	1	Volume	0	0.0	100.0	1.0	50.0			
P	0F00000E	2	Bass	0	0.0	100.0	1.0	50.0			
P	0F00000E	3	Middle	0	0.0	100.0	1.0	50.0			
P	0F00000E	4	Treble	0	0.0	100.0	1.0	50.0			
E	0F00000F	Sound Clone 16	CLONE	Sound Clone	
P	0F00000F	0	Gain	0	0.0	100.0	1.0	50.0			
P	0F00000F	1	Volume	0	0.0	100.0	1.0	50.0			
P	0F00000F	2	Bass	0	0.0	100.0	1.0	50.0			
P	0F00000F	3	Middle	0	0.0	100.0	1.0	50.0			
P	0F00000F	4	Treble	0	0.0	100.0	1.0	50.0			
E	0F000010	Sound Clone 17	CLONE	Sound Clone	
P	0F000010	0	Gain	0	0.0	100.0	1.0	50.0			
P	0F000010	1	Volume	0	0.0	100.0	1.0	50.0			
P	0F000010	2	Bass	0	0.0	100.0	1.0	50.0			
P	0F000010	3	Middle	0	0.0	100.0	1.0	50.0			
P	0F000010	4	Treble	0	0.0	100.0	1.0	50.0			
E	0F000011	Sound Clone 18	CLONE	Sound Clone	
P	0F000011	0	Gain	0	0.0	100.0	1.0	50.0			
P	0F000011	1	Volume	0	0.0	100.0	1.0	50.0			
P	0F000011	2	Bass	0	0.0	100.0	1.0	50.0			
P	0F000011	3	Middle	0	0.0	100.0	1.0	50.0			
P	0F000011	4	Treble	0	0.0	100.0	1.0	50.0			
E	0F000012	Sound Clone 19	CLONE	Sound Clone	
P	0F000012	0	Gain	0	0.0	100.0	1.0	50.0			
P	0F000012	1	Volume	0	0.0	100.0	1.0	50.0			
P	0F000012	2	Bass	0	0.0	100.0	1.0	50.0			
P	0F000012	3	Middle	0	0.0	100.0	1.0	50.0			
P	0F000012	4	Treble	0	0.0	100.0	1.0	50.0			
E	0F000013	Sound Clone 20	CLONE	Sound Clone	
P	0F000013	0	Gain	0	0.0	100.0	1.0	50.0			
P	0F000013	1	Volume	0	0.0	100.0	1.0	50.0			
P	0F000013	2	Bass	0	0.0	100.0	1.0	50.0			
P	0F000013	3	Middle	0	0.0	100.0	1.0	50.0			
P	0F000013	4	Treble	0	0.0	100.0	1.0	50.0			
E	0F000014	Sound Clone 21	CLONE	Sound Clone	
P	0F000014	0	Gain	0	0.0	100.0	1.0	50.0			
P	0F000014	1	Volume	0	0.0	100.0	1.0	50.0			
P	0F000014	2	Bass	0	0.0	100.0	1.0	50.0			
P	0F000014	3	Middle	0	0.0	100.0	1.0	50.0			
P	0F000014	4	Treble	0	0.0	100.0	1.0	50.0			
E	0F000015	Sound Clone 22	CLONE	Sound Clone	
P	0F000015	0	Gain	0	0.0	100.0	1.0	50.0			
P	0F000015	1	Volume	0	0.0	100.0	1.0	50.0			
P	0F000015	2	Bass	0	0.0	100.0	1.0	50.0			
P	0F000015	3	Middle	0	0.0	100.0	1.0	50.0			
P	0F000015	4	Treble	0	0.0	100.0	1.0	50.0			
E	0F000016	Sound Clone 23	CLONE	Sound Clone	
P	0F000016	0	Gain	0	0.0	100.0	1.0	50.0			
P	0F000016	1	Volume	0	0.0	100.0	1.0	50.0			
P	0F000016	2	Bass	0	0.0	100.0	1.0	50.0			
P	0F000016	3	Middle	0	0.0	100.0	1.0	50.0			
P	0F000016	4	Treble	0	0.0	100.0	1.0	50.0			
E	0F000017	Sound Clone 24	CLONE	Sound Clone	
P	0F000017	0	Gain	0	0.0	100.0	1.0	50.0			
P	0F000017	1	Volume	0	0.0	100.0	1.0	50.0			
P	0F000017	2	Bass	0	0.0	100.0	1.0	50.0			
P	0F000017	3	Middle	0	0.0	100.0	1.0	50.0			
P	0F000017	4	Treble	0	0.0	100.0	1.0	50.0			
E	0F000018	Sound Clone 25	CLONE	Sound Clone	
P	0F000018	0	Gain	0	0.0	100.0	1.0	50.0			
P	0F000018	1	Volume	0	0.0	100.0	1.0	50.0			
P	0F000018	2	Bass	0	0.0	100.0	1.0	50.0			
P	0F000018	3	Middle	0	0.0	100.0	1.0	50.0			
P	0F000018	4	Treble	0	0.0	100.0	1.0	50.0			
E	0F000019	Sound Clone 26	CLONE	Sound Clone	
P	0F000019	0	Gain	0	0.0	100.0	1.0	50.0			
P	0F000019	1	Volume	0	0.0	100.0	1.0	50.0			
P	0F000019	2	Bass	0	0.0	100.0	1.0	50.0			
P	0F000019	3	Middle	0	0.0	100.0	1.0	50.0			
P	0F000019	4	Treble	0	0.0	100.0	1.0	50.0			
E	0F00001A	Sound Clone 27	CLONE	Sound Clone	
P	0F00001A	0	Gain	0	0.0	100.0	1.0	50.0			
P	0F00001A	1	Volume	0	0.0	100.0	1.0	50.0			
P	0F00001A	2	Bass	0	0.0	100.0	1.0	50.0			
P	0F00001A	3	Middle	0	0.0	100.0	1.0	50.0			
P	0F00001A	4	Treble	0	0.0	100.0	1.0	50.0			
E	0F00001B	Sound Clone 28	CLONE	Sound Clone	
P	0F00001B	0	Gain	0	0.0	100.0	1.0	50.0			
P	0F00001B	1	Volume	0	0.0	100.0	1.0	50.0			
P	0F00001B	2	Bass	0	0.0	100.0	1.0	50.0			
P	0F00001B	3	Middle	0	0.0	100.0	1.0	50.0			
P	0F00001B	4	Treble	0	0.0	100.0	1.0	50.0			
E	0F00001C	Sound Clone 29	CLONE	Sound Clone	
P	0F00001C	0	Gain	0	0.0	100.0	1.0	50.0			
P	0F00001C	1	Volume	0	0.0	100.0	1.0	50.0			
P	0F00001C	2	Bass	0	0.0	100.0	1.0	50.0			
P	0F00001C	3	Middle	0	0.0	100.0	1.0	50.0			
P	0F00001C	4	Treble	0	0.0	100.0	1.0	50.0			
E	0F00001D	Sound Clone 30	CLONE	Sound Clone	
P	0F00001D	0	Gain	0	0.0	100.0	1.0	50.0			
P	0F00001D	1	Volume	0	0.0	100.0	1.0	50.0			
P	0F00001D	2	Bass	0	0.0	100.0	1.0	50.0			
P	0F00001D	3	Middle	0	0.0	100.0	1.0	50.0			
P	0F00001D	4	Treble	0	0.0	100.0	1.0	50.0			
E	10000000	NAM Slot 1	NAM	NAM Loader	
P	10000000	0	Input	0	-20.0	20.0	0.1	0.0			
P	10000000	1	Output	0	-20.0	20.0	0.1	0.0			
P	10000000	2	Bass	0	0.0	100.0	1.0	50.0			
P	10000000	3	Middle	0	0.0	100.0	1.0	50.0			
P	10000000	4	Treble	0	0.0	100.0	1.0	50.0			
E	10000001	NAM Slot 2	NAM	NAM Loader	
P	10000001	0	Input	0	-20.0	20.0	0.1	0.0			
P	10000001	1	Output	0	-20.0	20.0	0.1	0.0			
P	10000001	2	Bass	0	0.0	100.0	1.0	50.0			
P	10000001	3	Middle	0	0.0	100.0	1.0	50.0			
P	10000001	4	Treble	0	0.0	100.0	1.0	50.0			
E	10000002	NAM Slot 3	NAM	NAM Loader	
P	10000002	0	Input	0	-20.0	20.0	0.1	0.0			
P	10000002	1	Output	0	-20.0	20.0	0.1	0.0			
P	10000002	2	Bass	0	0.0	100.0	1.0	50.0			
P	10000002	3	Middle	0	0.0	100.0	1.0	50.0			
P	10000002	4	Treble	0	0.0	100.0	1.0	50.0			
E	10000003	NAM Slot 4	NAM	NAM Loader	
P	10000003	0	Input	0	-20.0	20.0	0.1	0.0			
P	10000003	1	Output	0	-20.0	20.0	0.1	0.0			
P	10000003	2	Bass	0	0.0	100.0	1.0	50.0			
P	10000003	3	Middle	0	0.0	100.0	1.0	50.0			
P	10000003	4	Treble	0	0.0	100.0	1.0	50.0			
E	10000004	NAM Slot 5	NAM	NAM Loader	
P	10000004	0	Input	0	-20.0	20.0	0.1	0.0			
P	10000004	1	Output	0	-20.0	20.0	0.1	0.0			
P	10000004	2	Bass	0	0.0	100.0	1.0	50.0			
P	10000004	3	Middle	0	0.0	100.0	1.0	50.0			
P	10000004	4	Treble	0	0.0	100.0	1.0	50.0			
E	10000005	NAM Slot 6	NAM	NAM Loader	
P	10000005	0	Input	0	-20.0	20.0	0.1	0.0			
P	10000005	1	Output	0	-20.0	20.0	0.1	0.0			
P	10000005	2	Bass	0	0.0	100.0	1.0	50.0			
P	10000005	3	Middle	0	0.0	100.0	1.0	50.0			
P	10000005	4	Treble	0	0.0	100.0	1.0	50.0			
E	10000006	NAM Slot 7	NAM	NAM Loader	
P	10000006	0	Input	0	-20.0	20.0	0.1	0.0			
P	10000006	1	Output	0	-20.0	20.0	0.1	0.0			
P	10000006	2	Bass	0	0.0	100.0	1.0	50.0			
P	10000006	3	Middle	0	0.0	100.0	1.0	50.0			
P	10000006	4	Treble	0	0.0	100.0	1.0	50.0			
E	10000007	NAM Slot 8	NAM	NAM Loader	
P	10000007	0	Input	0	-20.0	20.0	0.1	0.0			
P	10000007	1	Output	0	-20.0	20.0	0.1	0.0			
P	10000007	2	Bass	0	0.0	100.0	1.0	50.0			
P	10000007	3	Middle	0	0.0	100.0	1.0	50.0			
P	10000007	4	Treble	0	0.0	100.0	1.0	50.0			
E	10000008	NAM Slot 9	NAM	NAM Loader	
P	10000008	0	Input	0	-20.0	20.0	0.1	0.0			
P	10000008	1	Output	0	-20.0	20.0	0.1	0.0			
P	10000008	2	Bass	0	0.0	100.0	1.0	50.0			
P	10000008	3	Middle	0	0.0	100.0	1.0	50.0			
P	10000008	4	Treble	0	0.0	100.0	1.0	50.0			
E	10000009	NAM Slot 10	NAM	NAM Loader	
P	10000009	0	Input	0	-20.0	20.0	0.1	0.0			
P	10000009	1	Output	0	-20.0	20.0	0.1	0.0			
P	10000009	2	Bass	0	0.0	100.0	1.0	50.0			
P	10000009	3	Middle	0	0.0	100.0	1.0	50.0			
P	10000009	4	Treble	0	0.0	100.0	1.0	50.0			
E	1000000A	NAM Slot 11	NAM	NAM Loader	
P	1000000A	0	Input	0	-20.0	20.0	0.1	0.0			
P	1000000A	1	Output	0	-20.0	20.0	0.1	0.0			
P	1000000A	2	Bass	0	0.0	100.0	1.0	50.0			
P	1000000A	3	Middle	0	0.0	100.0	1.0	50.0			
P	1000000A	4	Treble	0	0.0	100.0	1.0	50.0			
E	1000000B	NAM Slot 12	NAM	NAM Loader	
P	1000000B	0	Input	0	-20.0	20.0	0.1	0.0			
P	1000000B	1	Output	0	-20.0	20.0	0.1	0.0			
P	1000000B	2	Bass	0	0.0	100.0	1.0	50.0			
P	1000000B	3	Middle	0	0.0	100.0	1.0	50.0			
P	1000000B	4	Treble	0	0.0	100.0	1.0	50.0			
E	1000000C	NAM Slot 13	NAM	NAM Loader	
P	1000000C	0	Input	0	-20.0	20.0	0.1	0.0			
P	1000000C	1	Output	0	-20.0	20.0	0.1	0.0			
P	1000000C	2	Bass	0	0.0	100.0	1.0	50.0			
P	1000000C	3	Middle	0	0.0	100.0	1.0	50.0			
P	1000000C	4	Treble	0	0.0	100.0	1.0	50.0			
E	1000000D	NAM Slot 14	NAM	NAM Loader	
P	1000000D	0	Input	0	-20.0	20.0	0.1	0.0			
P	1000000D	1	Output	0	-20.0	20.0	0.1	0.0			
P	1000000D	2	Bass	0	0.0	100.0	1.0	50.0			
P	1000000D	3	Middle	0	0.0	100.0	1.0	50.0			
P	1000000D	4	Treble	0	0.0	100.0	1.0	50.0			
E	1000000E	NAM Slot 15	NAM	NAM Loader	
P	1000000E	0	Input	0	-20.0	20.0	0.1	0.0			
P	1000000E	1	Output	0	-20.0	20.0	0.1	0.0			
P	1000000E	2	Bass	0	0.0	100.0	1.0	50.0			
P	1000000E	3	Middle	0	0.0	100.0	1.0	50.0			
P	1000000E	4	Treble	0	0.0	100.0	1.0	50.0			
E	1000000F	NAM Slot 16	NAM	NAM Loader	
P	1000000F	0	Input	0	-20.0	20.0	0.1	0.0			
P	1000000F	1	Output	0	-20.0	20.0	0.1	0.0			
P	1000000F	2	Bass	0	0.0	100.0	1.0	50.0			
P	1000000F	3	Middle	0	0.0	100.0	1.0	50.0			
P	1000000F	4	Treble	0	0.0	100.0	1.0	50.0			
E	10000010	NAM Slot 17	NAM	NAM Loader	
P	10000010	0	Input	0	-20.0	20.0	0.1	0.0			
P	10000010	1	Output	0	-20.0	20.0	0.1	0.0			
P	10000010	2	Bass	0	0.0	100.0	1.0	50.0			
P	10000010	3	Middle	0	0.0	100.0	1.0	50.0			
P	10000010	4	Treble	0	0.0	100.0	1.0	50.0			
E	10000011	NAM Slot 18	NAM	NAM Loader	
P	10000011	0	Input	0	-20.0	20.0	0.1	0.0			
P	10000011	1	Output	0	-20.0	20.0	0.1	0.0			
P	10000011	2	Bass	0	0.0	100.0	1.0	50.0			
P	10000011	3	Middle	0	0.0	100.0	1.0	50.0			
P	10000011	4	Treble	0	0.0	100.0	1.0	50.0			
E	10000012	NAM Slot 19	NAM	NAM Loader	
P	10000012	0	Input	0	-20.0	20.0	0.1	0.0			
P	10000012	1	Output	0	-20.0	20.0	0.1	0.0			
P	10000012	2	Bass	0	0.0	100.0	1.0	50.0			
P	10000012	3	Middle	0	0.0	100.0	1.0	50.0			
P	10000012	4	Treble	0	0.0	100.0	1.0	50.0			
E	10000013	NAM Slot 20	NAM	NAM Loader	
P	10000013	0	Input	0	-20.0	20.0	0.1	0.0			
P	10000013	1	Output	0	-20.0	20.0	0.1	0.0			
P	10000013	2	Bass	0	0.0	100.0	1.0	50.0			
P	10000013	3	Middle	0	0.0	100.0	1.0	50.0			
P	10000013	4	Treble	0	0.0	100.0	1.0	50.0			
E	10000014	NAM Slot 21	NAM	NAM Loader	
P	10000014	0	Input	0	-20.0	20.0	0.1	0.0			
P	10000014	1	Output	0	-20.0	20.0	0.1	0.0			
P	10000014	2	Bass	0	0.0	100.0	1.0	50.0			
P	10000014	3	Middle	0	0.0	100.0	1.0	50.0			
P	10000014	4	Treble	0	0.0	100.0	1.0	50.0			
E	10000015	NAM Slot 22	NAM	NAM Loader	
P	10000015	0	Input	0	-20.0	20.0	0.1	0.0			
P	10000015	1	Output	0	-20.0	20.0	0.1	0.0			
P	10000015	2	Bass	0	0.0	100.0	1.0	50.0			
P	10000015	3	Middle	0	0.0	100.0	1.0	50.0			
P	10000015	4	Treble	0	0.0	100.0	1.0	50.0			
E	10000016	NAM Slot 23	NAM	NAM Loader	
P	10000016	0	Input	0	-20.0	20.0	0.1	0.0			
P	10000016	1	Output	0	-20.0	20.0	0.1	0.0			
P	10000016	2	Bass	0	0.0	100.0	1.0	50.0			
P	10000016	3	Middle	0	0.0	100.0	1.0	50.0			
P	10000016	4	Treble	0	0.0	100.0	1.0	50.0			
E	10000017	NAM Slot 24	NAM	NAM Loader	
P	10000017	0	Input	0	-20.0	20.0	0.1	0.0			
P	10000017	1	Output	0	-20.0	20.0	0.1	0.0			
P	10000017	2	Bass	0	0.0	100.0	1.0	50.0			
P	10000017	3	Middle	0	0.0	100.0	1.0	50.0			
P	10000017	4	Treble	0	0.0	100.0	1.0	50.0			
E	10000018	NAM Slot 25	NAM	NAM Loader	
P	10000018	0	Input	0	-20.0	20.0	0.1	0.0			
P	10000018	1	Output	0	-20.0	20.0	0.1	0.0			
P	10000018	2	Bass	0	0.0	100.0	1.0	50.0			
P	10000018	3	Middle	0	0.0	100.0	1.0	50.0			
P	10000018	4	Treble	0	0.0	100.0	1.0	50.0			
E	10000019	NAM Slot 26	NAM	NAM Loader	
P	10000019	0	Input	0	-20.0	20.0	0.1	0.0			
P	10000019	1	Output	0	-20.0	20.0	0.1	0.0			
P	10000019	2	Bass	0	0.0	100.0	1.0	50.0			
P	10000019	3	Middle	0	0.0	100.0	1.0	50.0			
P	10000019	4	Treble	0	0.0	100.0	1.0	50.0			
E	1000001A	NAM Slot 27	NAM	NAM Loader	
P	1000001A	0	Input	0	-20.0	20.0	0.1	0.0			
P	1000001A	1	Output	0	-20.0	20.0	0.1	0.0			
P	1000001A	2	Bass	0	0.0	100.0	1.0	50.0			
P	1000001A	3	Middle	0	0.0	100.0	1.0	50.0			
P	1000001A	4	Treble	0	0.0	100.0	1.0	50.0			
E	1000001B	NAM Slot 28	NAM	NAM Loader	
P	1000001B	0	Input	0	-20.0	20.0	0.1	0.0			
P	1000001B	1	Output	0	-20.0	20.0	0.1	0.0			
P	1000001B	2	Bass	0	0.0	100.0	1.0	50.0			
P	1000001B	3	Middle	0	0.0	100.0	1.0	50.0			
P	1000001B	4	Treble	0	0.0	100.0	1.0	50.0			
E	1000001C	NAM Slot 29	NAM	NAM Loader	
P	1000001C	0	Input	0	-20.0	20.0	0.1	0.0			
P	1000001C	1	Output	0	-20.0	20.0	0.1	0.0			
P	1000001C	2	Bass	0	0.0	100.0	1.0	50.0			
P	1000001C	3	Middle	0	0.0	100.0	1.0	50.0			
P	1000001C	4	Treble	0	0.0	100.0	1.0	50.0			
E	1000001D	NAM Slot 30	NAM	NAM Loader	
P	1000001D	0	Input	0	-20.0	20.0	0.1	0.0			
P	1000001D	1	Output	0	-20.0	20.0	0.1	0.0			
P	1000001D	2	Bass	0	0.0	100.0	1.0	50.0			
P	1000001D	3	Middle	0	0.0	100.0	1.0	50.0			
P	1000001D	4	Treble	0	0.0	100.0	1.0	50.0			
"""#
}
