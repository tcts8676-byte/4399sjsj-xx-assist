using System;
using System.IO;
using System.Security.Cryptography;
using System.Text;

namespace SjsjHost
{
    public static class CryptoHelper
    {
        private const string Passphrase = "lzYW5qaXVqa";

        public static string EncryptAesForPtlogin(string plaintext)
        {
            byte[] salt = new byte[8];
            using (var rng = RandomNumberGenerator.Create())
                rng.GetBytes(salt);

            byte[] passBytes = Encoding.UTF8.GetBytes(Passphrase);
            var keyMat = new System.Collections.Generic.List<byte>();
            var md5 = MD5.Create();
            byte[] prev = Array.Empty<byte>();

            while (keyMat.Count < 48)
            {
                byte[] buf = new byte[prev.Length + passBytes.Length + salt.Length];
                if (prev.Length > 0)
                    Buffer.BlockCopy(prev, 0, buf, 0, prev.Length);
                Buffer.BlockCopy(passBytes, 0, buf, prev.Length, passBytes.Length);
                Buffer.BlockCopy(salt, 0, buf, prev.Length + passBytes.Length, salt.Length);

                byte[] h = md5.ComputeHash(buf);
                keyMat.AddRange(h);
                prev = h;
            }

            byte[] key = keyMat.GetRange(0, 32).ToArray();
            byte[] iv = keyMat.GetRange(32, 16).ToArray();

            using (var aes = Aes.Create())
            {
                aes.Mode = CipherMode.CBC;
                aes.Padding = PaddingMode.PKCS7;
                aes.Key = key;
                aes.IV = iv;

                using (var encryptor = aes.CreateEncryptor())
                {
                    byte[] plainBytes = Encoding.UTF8.GetBytes(plaintext);
                    byte[] ct = encryptor.TransformFinalBlock(plainBytes, 0, plainBytes.Length);

                    byte[] output = new byte[16 + ct.Length];
                    Buffer.BlockCopy(Encoding.ASCII.GetBytes("Salted__"), 0, output, 0, 8);
                    Buffer.BlockCopy(salt, 0, output, 8, 8);
                    Buffer.BlockCopy(ct, 0, output, 16, ct.Length);

                    return Convert.ToBase64String(output);
                }
            }
        }
    }
}
