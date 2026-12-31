package com.metamind.stria

import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import java.io.File
import java.io.IOException
import java.io.RandomAccessFile
import java.nio.ByteBuffer
import java.nio.ByteOrder

/**
 * Converts a compressed audio file (MP3, OGG, FLAC, M4A, AAC, ...) to WAV
 * with Android's built-in decoders, so the sampler can load it.
 *
 * Streams to disk (memory use stays flat), keeps at most maxMs of audio,
 * gives up after [TIMEOUT_MS] and always releases the decoder. The decoder's
 * PCM bytes are written unchanged under a matching WAV header. The output
 * appears only when complete: it is written to a temporary file that is
 * renamed at the end.
 *
 * The extractor's track format goes to the decoder unchanged, so Android
 * trims MP3/AAC encoder delay and padding itself. Do not trim again here.
 */
object AudioFileConverter {
    private const val TIMEOUT_MS = 30_000L
    private const val DEQUEUE_TIMEOUT_US = 10_000L
    private const val HEADER_BYTES = 44

    // AudioFormat.ENCODING_PCM_24BIT_PACKED and ENCODING_PCM_32BIT (API 31).
    private const val ENCODING_PCM_24 = 21
    private const val ENCODING_PCM_32 = 22

    private data class Pcm(val rate: Int, val channels: Int, val encoding: Int) {
        val bits: Int
            get() = when (encoding) {
                AudioFormat.ENCODING_PCM_8BIT -> 8
                AudioFormat.ENCODING_PCM_16BIT -> 16
                ENCODING_PCM_24 -> 24
                else -> 32
            }
        val frameBytes: Int get() = channels * bits / 8
    }

    fun convertToWav(inPath: String, outFile: File, maxMs: Long) {
        val deadline = System.currentTimeMillis() + TIMEOUT_MS
        val part = File.createTempFile("convert", ".part", outFile.parentFile)
        val extractor = MediaExtractor()
        var codec: MediaCodec? = null
        var complete = false
        try {
            try {
                extractor.setDataSource(inPath)
            } catch (e: IOException) {
                throw IOException("the file is damaged or not a supported audio file", e)
            }
            val track = (0 until extractor.trackCount).firstOrNull {
                extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)
                    ?.startsWith("audio/") == true
            } ?: throw IOException("no audio found in the file")
            extractor.selectTrack(track)
            val format = extractor.getTrackFormat(track)
            val mime = format.getString(MediaFormat.KEY_MIME)!!
            val decoder = try {
                MediaCodec.createDecoderByType(mime)
            } catch (e: Exception) {
                throw IOException("this phone has no decoder for $mime", e)
            }
            codec = decoder
            decoder.configure(format, null, null, 0)
            decoder.start()

            RandomAccessFile(part, "rw").use { out ->
                out.write(ByteArray(HEADER_BYTES))
                val info = MediaCodec.BufferInfo()
                var chunk = ByteArray(0)
                var pcm: Pcm? = null
                var maxBytes = 0L
                var dataBytes = 0L
                var inputDone = false
                while (true) {
                    if (System.currentTimeMillis() > deadline) {
                        throw IOException("decoding took too long")
                    }
                    if (!inputDone) {
                        val index = decoder.dequeueInputBuffer(DEQUEUE_TIMEOUT_US)
                        if (index >= 0) {
                            val input = decoder.getInputBuffer(index)!!
                            val size = extractor.readSampleData(input, 0)
                            if (size < 0) {
                                decoder.queueInputBuffer(
                                    index, 0, 0, 0,
                                    MediaCodec.BUFFER_FLAG_END_OF_STREAM,
                                )
                                inputDone = true
                            } else {
                                decoder.queueInputBuffer(
                                    index, 0, size, extractor.sampleTime, 0,
                                )
                                extractor.advance()
                            }
                        }
                    }

                    val index = decoder.dequeueOutputBuffer(info, DEQUEUE_TIMEOUT_US)
                    if (index == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                        val next = pcmOf(decoder.outputFormat)
                        if (dataBytes > 0 && next != pcm) {
                            throw IOException("the audio format changes inside the file")
                        }
                        pcm = next
                        maxBytes = maxBytesFor(next, maxMs)
                        continue
                    }
                    if (index < 0) continue

                    val current = pcm ?: pcmOf(decoder.outputFormat).also {
                        pcm = it
                        maxBytes = maxBytesFor(it, maxMs)
                    }
                    val take = minOf(info.size.toLong(), maxBytes - dataBytes).toInt()
                    if (take > 0) {
                        val buffer = decoder.getOutputBuffer(index)!!
                        buffer.limit(info.offset + take)
                        buffer.position(info.offset)
                        if (chunk.size < take) chunk = ByteArray(take)
                        buffer.get(chunk, 0, take)
                        out.write(chunk, 0, take)
                        dataBytes += take
                    }
                    decoder.releaseOutputBuffer(index, false)
                    val ended = info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0
                    if (ended || dataBytes >= maxBytes) {
                        if (dataBytes == 0L) throw IOException("no audio could be decoded")
                        writeHeader(out, current, dataBytes)
                        break
                    }
                }
            }
            if (!part.renameTo(outFile)) throw IOException("could not save the converted file")
            complete = true
        } catch (e: IllegalStateException) {
            // Decoder failures (MediaCodec.CodecException included) surface this way.
            throw IOException("this phone's decoder could not read the file", e)
        } catch (e: IllegalArgumentException) {
            throw IOException("this phone's decoder could not read the file", e)
        } finally {
            try {
                codec?.release()
            } catch (_: Throwable) {
            }
            try {
                extractor.release()
            } catch (_: Throwable) {
            }
            if (!complete) part.delete()
        }
    }

    private fun pcmOf(format: MediaFormat): Pcm {
        val encoding = if (format.containsKey(MediaFormat.KEY_PCM_ENCODING)) {
            format.getInteger(MediaFormat.KEY_PCM_ENCODING)
        } else {
            AudioFormat.ENCODING_PCM_16BIT
        }
        val pcm = Pcm(
            format.getInteger(MediaFormat.KEY_SAMPLE_RATE),
            format.getInteger(MediaFormat.KEY_CHANNEL_COUNT),
            encoding,
        )
        val supported = encoding == AudioFormat.ENCODING_PCM_8BIT ||
            encoding == AudioFormat.ENCODING_PCM_16BIT ||
            encoding == ENCODING_PCM_24 ||
            encoding == ENCODING_PCM_32 ||
            encoding == AudioFormat.ENCODING_PCM_FLOAT
        if (!supported || pcm.rate <= 0 || pcm.channels <= 0) {
            throw IOException("unsupported decoded audio format")
        }
        return pcm
    }

    /** Whole frames in maxMs of audio, as bytes (WAV sizes are 32-bit). */
    private fun maxBytesFor(pcm: Pcm, maxMs: Long): Long {
        val bytes = pcm.rate.toLong() * maxMs / 1000 * pcm.frameBytes
        if (bytes > Int.MAX_VALUE - HEADER_BYTES) throw IOException("the audio format is too large")
        return bytes
    }

    private fun writeHeader(out: RandomAccessFile, pcm: Pcm, dataBytes: Long) {
        // RIFF chunks are word aligned: odd-sized data gets a pad byte.
        val pad = (dataBytes and 1L).toInt()
        if (pad != 0) out.write(0)
        val header = ByteBuffer.allocate(HEADER_BYTES).order(ByteOrder.LITTLE_ENDIAN)
        header.put("RIFF".toByteArray(Charsets.US_ASCII))
        header.putInt((36 + dataBytes + pad).toInt())
        header.put("WAVEfmt ".toByteArray(Charsets.US_ASCII))
        header.putInt(16)
        val float = pcm.encoding == AudioFormat.ENCODING_PCM_FLOAT
        header.putShort((if (float) 3 else 1).toShort())
        header.putShort(pcm.channels.toShort())
        header.putInt(pcm.rate)
        header.putInt(pcm.rate * pcm.frameBytes)
        header.putShort(pcm.frameBytes.toShort())
        header.putShort(pcm.bits.toShort())
        header.put("data".toByteArray(Charsets.US_ASCII))
        header.putInt(dataBytes.toInt())
        out.seek(0)
        out.write(header.array())
    }
}
