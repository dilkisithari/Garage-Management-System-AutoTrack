using System.Data;
using System.Text.RegularExpressions;
using Dapper;
using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;

namespace AutoTrack.Data;

/// <summary>
/// Runs the .sql files in Database/schema, triggers, procedures, views and
/// security (in that order, files in name order) every time the app starts.
/// Every script is safe to run again (IF NOT EXISTS / CREATE OR ALTER).
/// In Development it also runs Database/seed.
/// </summary>
public static partial class DatabaseScriptRunner
{
    private static readonly string[] Folders = ["schema", "triggers", "procedures", "views", "security"];

    public static async Task RunAsync(AutoTrackDbContext db, string contentRootPath, bool includeSeed)
    {
        var connection = db.Database.GetDbConnection();
        if (connection.State != ConnectionState.Open)
            await connection.OpenAsync();

        var folders = includeSeed ? Folders.Append("seed") : Folders;
        foreach (var folder in folders)
        {
            var directory = Path.Combine(contentRootPath, "Database", folder);
            if (!Directory.Exists(directory))
                continue;

            var files = Directory.GetFiles(directory, "*.sql")
                .OrderBy(path => path, StringComparer.OrdinalIgnoreCase);
            foreach (var file in files)
            {
                var script = await File.ReadAllTextAsync(file);
                foreach (var batch in GoBatchRegex().Split(script).Where(b => !string.IsNullOrWhiteSpace(b)))
                {
                    try
                    {
                        await connection.ExecuteAsync(batch);
                    }
                    catch (SqlException ex)
                    {
                        throw new InvalidOperationException(
                            $"Database script Database/{folder}/{Path.GetFileName(file)} failed: {ex.Message}", ex);
                    }
                }
            }
        }
    }

    [GeneratedRegex(@"^\s*GO\s*$", RegexOptions.Multiline | RegexOptions.IgnoreCase)]
    private static partial Regex GoBatchRegex();
}
