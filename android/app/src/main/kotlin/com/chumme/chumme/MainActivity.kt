package com.chumme.chumme

import com.ryanheise.audioservice.AudioServiceActivity

// audio_service's activity shares one Flutter engine with the background
// music service, so the player keeps running when the activity closes.
class MainActivity : AudioServiceActivity()
