// Minimal C# runtime veneer contract for generated Veyl.Generated component wrappers.
// SPDX-License-Identifier: Apache-2.0 OR MIT
#nullable enable

using System;

namespace Veyl.Runtime
{
    public sealed class VeylException : Exception
    {
        public uint StatusCode { get; }
        public VeylException(uint statusCode, string message) : base(message)
        {
            StatusCode = statusCode;
        }
    }

    public readonly struct VeylBundle : IDisposable
    {
        public ulong Handle { get; }
        public VeylBundle(ulong handle) => Handle = handle;
        public void Dispose() { }
    }

    public readonly struct VeylWindow : IDisposable
    {
        public ulong Handle { get; }
        public VeylWindow(ulong handle) => Handle = handle;
        public void Dispose() { }
    }

    public readonly struct VeylComponent : IDisposable
    {
        public ulong Handle { get; }
        public VeylComponent(ulong handle) => Handle = handle;
        public void Dispose() { }
    }

    public interface IVeylHost
    {
        VeylComponent FindComponent(VeylBundle bundle, string qualifiedName, ulong interfaceHash);
        ulong Mount(VeylWindow window, VeylComponent component);
        void Unmount(ulong instanceHandle);
        bool GetBool(ulong instanceHandle, uint slot);
        void SetBool(ulong instanceHandle, uint slot, bool value);
        long GetI64(ulong instanceHandle, uint slot);
        void SetI64(ulong instanceHandle, uint slot, long value);
        double GetF64(ulong instanceHandle, uint slot);
        void SetF64(ulong instanceHandle, uint slot, double value);
        string GetString(ulong instanceHandle, uint slot);
        void SetString(ulong instanceHandle, uint slot, string value);
        void SetTheme(ulong instanceHandle, uint themeIndex, byte modeBits);
    }

    public sealed class VeylInstance : IDisposable
    {
        private readonly IVeylHost _host;
        private readonly ulong _handle;
        private bool _disposed;

        public VeylInstance(IVeylHost host, ulong handle)
        {
            _host = host ?? throw new ArgumentNullException(nameof(host));
            _handle = handle;
        }

        public static VeylComponent FindComponent(IVeylHost host, VeylBundle bundle, string name, ulong hash)
            => host.FindComponent(bundle, name, hash);

        public static VeylInstance Mount(IVeylHost host, VeylWindow window, VeylComponent component)
            => new VeylInstance(host, host.Mount(window, component));

        public bool GetBool(uint slot) => _host.GetBool(_handle, slot);
        public void SetBool(uint slot, bool value) => _host.SetBool(_handle, slot, value);
        public long GetI64(uint slot) => _host.GetI64(_handle, slot);
        public void SetI64(uint slot, long value) => _host.SetI64(_handle, slot, value);
        public double GetF64(uint slot) => _host.GetF64(_handle, slot);
        public void SetF64(uint slot, double value) => _host.SetF64(_handle, slot, value);
        public string GetString(uint slot) => _host.GetString(_handle, slot);
        public void SetString(uint slot, string value) => _host.SetString(_handle, slot, value);
        public void SetTheme(uint themeIndex, byte modeBits = 0) => _host.SetTheme(_handle, themeIndex, modeBits);

        public void Dispose()
        {
            if (!_disposed)
            {
                _disposed = true;
                _host.Unmount(_handle);
            }
        }
    }
}
