module text;
fn SubpixelSettings? read_subpixel_settings() @private => subpixel_settings(1.8f,1,false,0.625f);
fn bool read_subpixel_rendering() @private => true;
