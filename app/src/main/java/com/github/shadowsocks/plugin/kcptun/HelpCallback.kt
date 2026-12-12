package com.github.shadowsocks.plugin.kcptun

import com.github.shadowsocks.plugin.PluginOptions

class HelpCallback : com.github.shadowsocks.plugin.HelpCallback() {
    override fun produceHelpMessage(options: PluginOptions): CharSequence {
        val output = ProcessBuilder(applicationInfo.nativeLibraryDir + "/libkcptun.so", "--help")
            .redirectErrorStream(true)
            .start()
            .inputStream.bufferedReader().useLines { lines ->
                lines.dropWhile { it != "GLOBAL OPTIONS:" }
                    .drop(1)
                    .takeWhile { it.length > 3 }
                    .filter { line ->
                        !line.startsWith("   --localaddr ") &&
                            !line.startsWith("   --log ") &&
                            !line.startsWith("   -c ") &&
                            !line.startsWith("   -V") &&
                            !line.startsWith("   --protect-path ") &&
                            !line.startsWith("   --pprof") &&
                            !line.startsWith("   --help,") &&
                            !line.startsWith("   --version,")
                    }
                    .joinToString("\n")
                    .replace(Regex(" {2,}"), "\n")
                    .replace("--", "")
                    .replace(" value", "=value")
                    .removePrefix("\n")
            }

        val examples = "\n\nSIP003u UDP tuning example:\n" +
            "udp-mode=fast3;udp-sndwnd=512;udp-rcvwnd=512;udp-acknodelay=true"
        return if (output.isEmpty()) examples.trimStart() else output + examples
    }
}
