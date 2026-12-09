using System;
using System.Diagnostics;
using System.IO;
using System.Windows.Forms;

internal static class LarpEasyEntry
{
    [STAThread]
    private static void Main()
    {
        const string title = "LARP1.3.0懒人启动器";
        try
        {
            string directory = AppDomain.CurrentDomain.BaseDirectory;
            string script = Path.Combine(directory, "bin", "launcher-panel.ps1");
            if (!File.Exists(script))
                throw new FileNotFoundException("找不到启动面板脚本。请把启动器放在 LARP 目录中。", script);

            string powershell = Path.Combine(Environment.SystemDirectory, "WindowsPowerShell", "v1.0", "powershell.exe");
            var options = new ProcessStartInfo
            {
                FileName = powershell,
                Arguments = "-NoProfile -STA -ExecutionPolicy Bypass -File \"" + script + "\"",
                WorkingDirectory = directory,
                UseShellExecute = false,
                CreateNoWindow = true
            };
            using (Process panel = Process.Start(options))
            {
                panel.WaitForExit();
                if (panel.ExitCode != 0)
                    throw new InvalidOperationException("启动面板没有正常打开。退出码：" + panel.ExitCode);
            }
        }
        catch (Exception error)
        {
            MessageBox.Show(error.Message, title, MessageBoxButtons.OK, MessageBoxIcon.Error);
        }
    }
}
