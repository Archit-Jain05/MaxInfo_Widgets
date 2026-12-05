// PulseAct: actions for the Pulse control-centre widget. Runs as the user, no window.
//   plan <guid>      switch the active power plan (what the Power Mode extension does)
//   legion <1|2|3>   ask PulseTemps (admin) for Legion mode Quiet / Balanced / Performance
//   temp-size        measure %TEMP%                                -> HKCU\Software\Pulse TempBytes
//   clean-temp       delete everything in %TEMP% that isn't in use -> TempFreed, TempBytes
//   todo-done <id>   tick a Microsoft To Do task off (queued in ToDoPending, then todo-flush)
//   todo-add <list> <guid> <hex>   add a task (title as hex UTF-8, so any text survives the command line)
//                    to a To Do list (queued in ToDoAdding, then todo-flush)
//   todo-undone <id> reopen a completed To Do task (cancels a tick still queued; else queued in ToDoReopening)
//   todo-delete <id> delete a To Do task (queued in ToDoDeleting, then todo-flush)
//   todo-completed   publish each list's recently completed tasks (ToDoDone) from PulseTemps' copy of the database
//   todo-flush       save queued ticks, new tasks and deletions into the To Do app's database, if the app is closed
//   nudge <x> <y> <w> <h>   move the cursor 1 px and back if it's inside that rectangle (and no button is
//                    held), so Rainmeter notices it's over a card that just appeared under it
//   disc <cover|-> <out.png> <px>   a picture-disc record for the media card: the cover cropped
//                    to a circle at exactly px (Rainmeter's Rotator can't scale), with vinyl
//                    grooves and a centre hole; "-" for a plain black record
// Cleaning never follows junctions or symlinks out of %TEMP%; a link is removed, not its target.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text;
using Microsoft.Win32;

class PulseAct
{
    [DllImport("powrprof.dll")]
    static extern uint PowerSetActiveScheme(IntPtr root, ref Guid scheme);

    static int Main(string[] args)
    {
        if (args.Length == 0) return 1;
        using (RegistryKey key = Registry.CurrentUser.CreateSubKey(@"Software\Pulse"))
        {
            string temp = Path.GetTempPath();
            switch (args[0])
            {
                case "plan":
                    Guid plan = new Guid(args[1]);
                    return (int)PowerSetActiveScheme(IntPtr.Zero, ref plan);
                case "legion":
                    int mode;
                    if (!int.TryParse(args[1], out mode) || mode < 1 || mode > 3) return 1;
                    key.SetValue("LegionRequest", mode, RegistryValueKind.DWord);
                    return 0;
                case "temp-size":
                    key.SetValue("TempBytes", Size(new DirectoryInfo(temp)).ToString());
                    return 0;
                case "clean-temp":
                    key.SetValue("TempBusy", 1, RegistryValueKind.DWord);
                    long before = Size(new DirectoryInfo(temp));
                    Clean(new DirectoryInfo(temp));
                    long after = Size(new DirectoryInfo(temp));
                    key.SetValue("TempFreed", Math.Max(0, before - after).ToString());
                    key.SetValue("TempBytes", after.ToString());
                    key.SetValue("TempBusy", 0, RegistryValueKind.DWord);
                    return 0;
                case "todo-done":
                    if (args.Length < 2 || args[1].Length == 0) return 1;
                    var pending = Pending(key);
                    if (!pending.Contains(args[1])) pending.Add(args[1]);
                    key.SetValue("ToDoPending", string.Join("\x1E", pending));
                    return FlushToDo(key);
                case "todo-add":
                    if (args.Length < 4 || args[1].Length == 0 || !System.Text.RegularExpressions.Regex.IsMatch(args[2], "^[0-9a-f]{32}$")) return 1;
                    string title;
                    try { title = Encoding.UTF8.GetString(Enumerable.Range(0, args[3].Length / 2).Select(i => Convert.ToByte(args[3].Substring(i * 2, 2), 16)).ToArray()).Trim(); }
                    catch { return 1; }
                    if (title.Length == 0 || title.Contains('\x1E') || title.Contains('\x1F') || args[1].Contains('\x1E') || args[1].Contains('\x1F')) return 1;
                    var adding = Adding(key);
                    if (!adding.Any(a => a.EndsWith("\x1F" + args[2]))) adding.Add(args[1] + "\x1F" + title + "\x1F" + args[2]);
                    key.SetValue("ToDoAdding", string.Join("\x1E", adding));
                    return FlushToDo(key);
                case "todo-undone":
                    if (args.Length < 2 || args[1].Length == 0 || args[1].Contains('\x1E')) return 1;
                    var ticks = Pending(key);
                    if (ticks.Remove(args[1])) { key.SetValue("ToDoPending", string.Join("\x1E", ticks)); return 0; }   // never saved
                    var reopening = Queue(key, "ToDoReopening");
                    if (!reopening.Contains(args[1])) reopening.Add(args[1]);
                    key.SetValue("ToDoReopening", string.Join("\x1E", reopening));
                    return FlushToDo(key);
                case "todo-delete":
                    if (args.Length < 2 || args[1].Length == 0 || args[1].Contains('\x1E')) return 1;
                    var deleting = Queue(key, "ToDoDeleting");
                    if (!deleting.Contains(args[1])) deleting.Add(args[1]);
                    key.SetValue("ToDoDeleting", string.Join("\x1E", deleting));
                    return FlushToDo(key);
                case "todo-completed":
                    return ToDoCompleted(key);
                case "todo-flush":
                    return FlushToDo(key);
                case "nudge":
                    int nx, ny, nw, nh;
                    if (args.Length < 5 || !int.TryParse(args[1], out nx) || !int.TryParse(args[2], out ny) || !int.TryParse(args[3], out nw) || !int.TryParse(args[4], out nh)) return 1;
                    return Nudge(nx, ny, nw, nh);
                case "disc":
                    int px;
                    if (args.Length < 4 || !int.TryParse(args[3], out px) || px < 16 || px > 2000) return 1;
                    return Disc(args[1], args[2], px);
            }
        }
        return 1;
    }

    // ---- Microsoft To Do ticks ---------------------------------------------------------------
    // A tick is written the way the To Do app records one itself: status Completed and today's
    // completed date, each with its *_changed flag set to 1, which is what the app's sync uploads
    // the next time it runs. Only while the app is closed (it holds the database open); until
    // then ticks wait in HKCU\Software\Pulse\ToDoPending (ids, \x1E-separated). Before every write
    // the database is backed up to %LOCALAPPDATA%\Pulse\ToDo\backup (the newest 5 kept). Runs as the
    // user, so the database keeps the permissions the app needs; the WAL is checkpointed and closed
    // so no new side files are left behind. Repeating tasks are never written here (the widget opens
    // To Do for those, since completing one in the app also creates the next occurrence).

    [DllImport("winsqlite3.dll")] static extern int sqlite3_open_v2(byte[] file, out IntPtr db, int flags, IntPtr vfs);
    [DllImport("winsqlite3.dll")] static extern int sqlite3_busy_timeout(IntPtr db, int ms);
    [DllImport("winsqlite3.dll")] static extern int sqlite3_exec(IntPtr db, byte[] sql, IntPtr callback, IntPtr arg, IntPtr err);
    [DllImport("winsqlite3.dll")] static extern int sqlite3_close(IntPtr db);

    static List<string> Pending(RegistryKey key)
    {
        string v = key.GetValue("ToDoPending") as string ?? "";
        return v.Split(new[] { '\x1E' }, StringSplitOptions.RemoveEmptyEntries).ToList();
    }

    // New tasks wait in HKCU\Software\Pulse\ToDoAdding (list id \x1F title \x1F guid, \x1E-separated) and are
    // written like the app writes one it made offline: a row with no online_id (the app's sync creates it
    // online) and a local_id of the same shape as its own. The guid comes from the widget, so a retry
    // can't add a task twice and the widget can tell when it has landed.
    static List<string> Adding(RegistryKey key)
    {
        string v = key.GetValue("ToDoAdding") as string ?? "";
        return v.Split(new[] { '\x1E' }, StringSplitOptions.RemoveEmptyEntries).ToList();
    }

    // Deletions wait in HKCU\Software\Pulse\ToDoDeleting (ids, \x1E-separated). A task already online is
    // marked the way the app's tables mark one: deleted = 1 (gone here) and delete_after_sync = 1 (the
    // app's sync deletes it online, then drops the row). One that never reached the server is just removed.
    static List<string> Queue(RegistryKey key, string name)
    {
        string v = key.GetValue(name) as string ?? "";
        return v.Split(new[] { '\x1E' }, StringSplitOptions.RemoveEmptyEntries).ToList();
    }

    static int FlushToDo(RegistryKey key)
    {
        var pending = Pending(key);
        var adding = Adding(key);
        var deleting = Queue(key, "ToDoDeleting");
        var reopening = Queue(key, "ToDoReopening");
        if (pending.Count == 0 && adding.Count == 0 && deleting.Count == 0 && reopening.Count == 0) return 0;
        if (Process.GetProcessesByName("Todo").Length > 0) return 2;   // app open: try again later
        string db = ToDoDatabase(key);
        if (db == null) return 1;

        Backup(db);
        IntPtr h;
        if (sqlite3_open_v2(Encoding.UTF8.GetBytes(db + "\0"), out h, 2, IntPtr.Zero) != 0) { sqlite3_close(h); return 1; }   // READWRITE
        try
        {
            sqlite3_busy_timeout(h, 3000);
            string now = DateTime.UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'");
            string today = DateTime.Now.ToString("yyyy-MM-dd");
            var sql = new StringBuilder("BEGIN;");
            foreach (string id in pending)
                sql.Append("UPDATE tasks SET status = 'Completed', status_changed = 1, completed_datetime = '" + today +
                    "', completed_datetime_changed = 1, last_modified_date_time = '" + now + "' WHERE local_id = '" +
                    id.Replace("'", "''") + "' AND status <> 'Completed' AND deleted = 0 AND coalesce(recurrence_type, '') = '';");
            foreach (string rec in adding)
            {
                string[] f = rec.Split('\x1F');
                if (f.Length < 3) continue;
                sql.Append("INSERT OR IGNORE INTO tasks (local_id, task_folder_local_id, status, subject, created_datetime, position, " +
                    "last_modified_date_time, nlp_context) VALUES (coalesce((SELECT substr(local_id, 1, length(local_id) - 32) FROM tasks " +
                    "WHERE local_id LIKE 'LOCAL_ID_windows:%' LIMIT 1), 'LOCAL_ID_') || '" + f[2] + "', '" + f[0].Replace("'", "''") +
                    "', 'NotStarted', '" + f[1].Replace("'", "''") + "', '" + now + "', '" + now + "', '" + now + "', 'None_None');");
            }
            // reopening: back to how an open task is stored (no completed date), each change flagged for sync
            foreach (string id in reopening)
                sql.Append("UPDATE tasks SET status = 'NotStarted', status_changed = 1, completed_datetime = NULL, " +
                    "completed_datetime_changed = 1, last_modified_date_time = '" + now + "' WHERE local_id = '" +
                    id.Replace("'", "''") + "' AND status = 'Completed' AND deleted = 0;");
            foreach (string id in deleting)
            {
                string q = id.Replace("'", "''");
                sql.Append("UPDATE tasks SET deleted = 1, delete_after_sync = 1, last_modified_date_time = '" + now +
                    "' WHERE local_id = '" + q + "' AND coalesce(online_id, '') <> '';");
                sql.Append("DELETE FROM tasks WHERE local_id = '" + q + "' AND coalesce(online_id, '') = '';");
            }
            sql.Append("COMMIT;");
            if (Exec(h, sql.ToString()) != 0) { Exec(h, "ROLLBACK;"); return 1; }
            Exec(h, "PRAGMA wal_checkpoint(TRUNCATE);");
        }
        finally { sqlite3_close(h); }
        key.SetValue("ToDoPending", "");
        key.SetValue("ToDoAdding", "");
        key.SetValue("ToDoDeleting", "");
        key.SetValue("ToDoReopening", "");
        return 0;
    }

    // ---- Completed tasks: the DONE_MAX most recent per list, read (read-only) from the copy PulseTemps keeps
    // in %LOCALAPPDATA%\Pulse\ToDo, so the app's own database is never opened for it. ToDoDone records:
    // title \x1F list id \x1F task id, newest first.
    const int DONE_MAX = 25;
    [DllImport("winsqlite3.dll")] static extern int sqlite3_prepare_v2(IntPtr db, byte[] sql, int bytes, out IntPtr stmt, IntPtr tail);
    [DllImport("winsqlite3.dll")] static extern int sqlite3_step(IntPtr stmt);
    [DllImport("winsqlite3.dll")] static extern IntPtr sqlite3_column_text(IntPtr stmt, int col);
    [DllImport("winsqlite3.dll")] static extern int sqlite3_finalize(IntPtr stmt);

    static int ToDoCompleted(RegistryKey key)
    {
        string db = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), @"Pulse\ToDo\todosqlite.db");
        if (!File.Exists(db)) return 1;
        IntPtr h, stmt;
        if (sqlite3_open_v2(Encoding.UTF8.GetBytes(db + "\0"), out h, 1, IntPtr.Zero) != 0) { sqlite3_close(h); return 1; }   // READONLY
        var sb = new StringBuilder();
        try
        {
            string q = "select subject, list, id from (select t.subject, f.local_id as list, t.local_id as id, " +
                "row_number() over (partition by f.local_id order by t.completed_datetime desc, t.last_modified_date_time desc) as n, " +
                "t.completed_datetime as c, t.last_modified_date_time as m " +
                "from tasks t join task_folders f on f.local_id = t.task_folder_local_id " +
                "where t.deleted = 0 and f.deleted = 0 and t.status = 'Completed') where n <= " + DONE_MAX + " order by c desc, m desc";
            if (sqlite3_prepare_v2(h, Encoding.UTF8.GetBytes(q + "\0"), -1, out stmt, IntPtr.Zero) != 0) return 1;
            while (sqlite3_step(stmt) == 100)   // SQLITE_ROW
            {
                if (sb.Length > 0) sb.Append('\x1E');
                for (int c = 0; c < 3; c++)
                {
                    if (c > 0) sb.Append('\x1F');
                    sb.Append((Utf8(sqlite3_column_text(stmt, c)) ?? "").Replace('\x1E', ' ').Replace('\x1F', ' '));
                }
            }
            sqlite3_finalize(stmt);
        }
        finally { sqlite3_close(h); }
        key.SetValue("ToDoDone", sb.ToString());
        return 0;
    }

    static string Utf8(IntPtr p)
    {
        if (p == IntPtr.Zero) return null;
        int n = 0;
        while (Marshal.ReadByte(p, n) != 0) n++;
        var b = new byte[n];
        Marshal.Copy(p, b, 0, n);
        return Encoding.UTF8.GetString(b);
    }

    static int Exec(IntPtr h, string sql) { return sqlite3_exec(h, Encoding.UTF8.GetBytes(sql + "\0"), IntPtr.Zero, IntPtr.Zero, IntPtr.Zero); }

    // The account the widget shows: ToDoAccount if set, else the one the app wrote to last.
    static string ToDoDatabase(RegistryKey key)
    {
        string root = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            @"Packages\Microsoft.Todos_8wekyb3d8bbwe\LocalState\AccountsRoot");
        if (!Directory.Exists(root)) return null;
        string pinned = key.GetValue("ToDoAccount") as string;
        if (!string.IsNullOrEmpty(pinned) && File.Exists(Path.Combine(root, pinned, "todosqlite.db")))
            return Path.Combine(root, pinned, "todosqlite.db");
        return Directory.GetDirectories(root).Select(d => Path.Combine(d, "todosqlite.db")).Where(File.Exists)
            .OrderByDescending(File.GetLastWriteTimeUtc).FirstOrDefault();
    }

    static void Backup(string db)
    {
        string dir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), @"Pulse\ToDo\backup",
            DateTime.Now.ToString("yyyyMMdd-HHmmss"));
        Directory.CreateDirectory(dir);
        foreach (string ext in new[] { "", "-wal", "-shm" })
            if (File.Exists(db + ext)) File.Copy(db + ext, Path.Combine(dir, "todosqlite.db" + ext), true);
        var all = new DirectoryInfo(Path.GetDirectoryName(dir)).GetDirectories().OrderByDescending(d => d.Name).ToList();
        foreach (var old in all.Skip(5)) { try { old.Delete(true); } catch { } }
    }

    // ---- Cursor nudge -------------------------------------------------------------------------
    // A card shown under a still cursor doesn't get the wheel until Rainmeter sees the mouse move over
    // it; a 1 px move and back (relative, so nothing visible) makes it notice.
    [DllImport("user32.dll")] static extern bool GetCursorPos(out NPoint p);
    [DllImport("user32.dll")] static extern short GetAsyncKeyState(int key);
    [DllImport("user32.dll")] static extern void mouse_event(int flags, int dx, int dy, int data, IntPtr extra);
    struct NPoint { public int X, Y; }

    static int Nudge(int x, int y, int w, int h)
    {
        NPoint p;
        if (!GetCursorPos(out p) || p.X < x || p.Y < y || p.X >= x + w || p.Y >= y + h) return 0;
        if (GetAsyncKeyState(0x01) < 0 || GetAsyncKeyState(0x02) < 0) return 0;   // dragging: leave it
        mouse_event(0x0001, 1, 0, 0, IntPtr.Zero);
        mouse_event(0x0001, -1, 0, 0, IntPtr.Zero);
        return 0;
    }

    // ---- Media card record -------------------------------------------------------------------
    // The cover's centre square, scaled to px and clipped to a circle; then faint concentric grooves
    // (they're round, so they look right at any rotation), a darker run-out ring near the middle and
    // the spindle hole. Written to a temp file and moved into place so Rainmeter never reads half.
    static int Disc(string cover, string output, int px)
    {
        using (var bmp = new System.Drawing.Bitmap(px, px, System.Drawing.Imaging.PixelFormat.Format32bppPArgb))
        using (var g = System.Drawing.Graphics.FromImage(bmp))
        {
            g.SmoothingMode = System.Drawing.Drawing2D.SmoothingMode.AntiAlias;
            g.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.HighQualityBicubic;
            g.PixelOffsetMode = System.Drawing.Drawing2D.PixelOffsetMode.HighQuality;
            g.Clear(System.Drawing.Color.Transparent);
            float c = px / 2f;
            using (var clip = new System.Drawing.Drawing2D.GraphicsPath())
            {
                clip.AddEllipse(0, 0, px, px);
                g.SetClip(clip);
                g.FillEllipse(new System.Drawing.SolidBrush(System.Drawing.Color.FromArgb(255, 14, 14, 16)), 0, 0, px, px);
                if (cover != "-" && File.Exists(cover))
                {
                    try
                    {
                        using (var fs = new FileStream(cover, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))
                        using (var art = System.Drawing.Image.FromStream(fs))
                        {
                            int side = Math.Min(art.Width, art.Height);
                            var src = new System.Drawing.Rectangle((art.Width - side) / 2, (art.Height - side) / 2, side, side);
                            g.DrawImage(art, new System.Drawing.Rectangle(0, 0, px, px), src, System.Drawing.GraphicsUnit.Pixel);
                        }
                    }
                    catch { }   // unreadable cover: a plain record
                }
                // grooves: faint dark rings, denser towards the edge
                for (float r = c * 0.42f; r < c - 1; r += Math.Max(1.6f, px / 130f))
                    using (var pen = new System.Drawing.Pen(System.Drawing.Color.FromArgb(r % 7 < 3.5 ? 46 : 22, 0, 0, 0), 0.8f))
                        g.DrawEllipse(pen, c - r, c - r, 2 * r, 2 * r);
                // a slightly darker band between the grooves and the label area, and the outer lip
                using (var pen = new System.Drawing.Pen(System.Drawing.Color.FromArgb(60, 0, 0, 0), px / 70f))
                    g.DrawEllipse(pen, c - c * 0.40f, c - c * 0.40f, c * 0.80f, c * 0.80f);
                using (var pen = new System.Drawing.Pen(System.Drawing.Color.FromArgb(110, 0, 0, 0), px / 60f))
                    g.DrawEllipse(pen, px / 120f, px / 120f, px - px / 60f, px - px / 60f);
                // spindle hole
                float h = px * 0.035f;
                g.FillEllipse(new System.Drawing.SolidBrush(System.Drawing.Color.FromArgb(255, 20, 20, 22)), c - h, c - h, 2 * h, 2 * h);
                g.FillEllipse(new System.Drawing.SolidBrush(System.Drawing.Color.FromArgb(255, 150, 152, 158)), c - h * 0.45f, c - h * 0.45f, h * 0.9f, h * 0.9f);
            }
            string tmp = output + ".tmp";
            bmp.Save(tmp, System.Drawing.Imaging.ImageFormat.Png);
            if (File.Exists(output)) File.Delete(output);
            File.Move(tmp, output);
        }
        return 0;
    }

    static bool IsLink(FileSystemInfo f) { return (f.Attributes & FileAttributes.ReparsePoint) != 0; }

    static long Size(DirectoryInfo dir)
    {
        long total = 0;
        try
        {
            foreach (FileInfo f in dir.EnumerateFiles()) { try { total += f.Length; } catch { } }
            foreach (DirectoryInfo d in dir.EnumerateDirectories()) if (!IsLink(d)) total += Size(d);
        }
        catch { }
        return total;
    }

    // Deletes the contents of dir (not dir itself); anything locked or in use is skipped.
    static void Clean(DirectoryInfo dir)
    {
        try
        {
            foreach (FileInfo f in dir.EnumerateFiles())
            {
                try { f.Attributes = FileAttributes.Normal; f.Delete(); } catch { }
            }
            foreach (DirectoryInfo d in dir.EnumerateDirectories())
            {
                try
                {
                    if (!IsLink(d)) Clean(d);
                    d.Delete(false);   // only succeeds once empty; for a link, removes just the link
                }
                catch { }
            }
        }
        catch { }
    }
}
