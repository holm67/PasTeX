unit DiagramCanvas;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Classes, Types, Graphics, IntfGraphics, LazCanvas;
type
  TDiagramCanvas=class
  private
    FSurface,FContext:Pointer;
    FPixels:TLazIntfImage;
    FRaster:TLazCanvas;
    FPoints:array of TPoint;
    FCount:Integer;
    FClosed,FEllipse:Boolean;
    procedure PaintPath(Stroke,Fill:TColor; Width,Opacity:Double; Dashed:Boolean);
    procedure PaintImage(Data:PLongWord; W,H:Integer; X,Y,Angle:Double);
  public
    constructor Create(Width,Height:Integer; Opaque:Boolean=True);
    destructor Destroy; override;
    function Ready:Boolean;
    procedure BeginPath;
    procedure MoveTo(X,Y:Double);
    procedure LineTo(X,Y:Double);
    procedure ClosePath;
    procedure Ellipse(X,Y,RX,RY:Double);
    procedure Paint(Stroke,Fill:TColor; Width:Double; const Dash:array of Double;
      Opacity:Double=1; Cap:Integer=0; Join:Integer=0);
    function Image(Bitmap:TBitmap; X,Y,Angle:Double; Dark:TBitmap=nil):Boolean;
    function MeshPatch(const Coordinates:array of Double; const Colors:array of TColor; Opacity:Double):Boolean;
    function Finish(Picture:TPicture):Boolean;
  end;
{$IFDEF LCLgtk3}
function DiagramBitmapData(Bitmap:TBitmap; out Data:PByte; out Stride:Integer):Boolean;
{$ENDIF}
implementation
uses SysUtils, Math, Dynlibs, PlatformLibraries, GraphType, FPImage, FPCanvas, VectorPreview
  {$IFDEF LCLgtk3}, Gtk3Objects{$ENDIF};
var LibraryHandle:TLibHandle; Loaded,Available,MeshAvailable:Boolean;
  surface_create:function(Format,Width,Height:Integer):Pointer; cdecl;
  context_create:function(Surface:Pointer):Pointer; cdecl;
  context_destroy,surface_destroy:procedure(Value:Pointer); cdecl;
  new_path,close_path,stroke_path,fill_preserve,save,restore,paint_all:procedure(Context:Pointer); cdecl;
  move_to,line_to,translate,scale:procedure(Context:Pointer; X,Y:Double); cdecl;
  arc:procedure(Context:Pointer; X,Y,Radius,A1,A2:Double); cdecl;
  set_source:procedure(Context:Pointer; R,G,B,A:Double); cdecl;
  set_width,rotate:procedure(Context:Pointer; Value:Double); cdecl;
  set_cap,set_join,set_antialias:procedure(Context:Pointer; Value:Integer); cdecl;
  set_dash:procedure(Context:Pointer; Values:PDouble; Count:Integer; Offset:Double); cdecl;
  image_data:function(Surface:Pointer):PByte; cdecl;
  image_stride:function(Surface:Pointer):Integer; cdecl;
  surface_flush,mark_dirty:procedure(Surface:Pointer); cdecl;
  {$IFDEF LCLgtk3}get_target:function(Context:Pointer):Pointer; cdecl;{$ENDIF}
  set_surface:procedure(Context,Surface:Pointer; X,Y:Double); cdecl;
  image_width,image_height:function(Surface:Pointer):Integer; cdecl;
  mesh_create:function:Pointer; cdecl;
  mesh_begin,mesh_end,pattern_destroy:procedure(Pattern:Pointer); cdecl;
  mesh_move,mesh_line:procedure(Pattern:Pointer; X,Y:Double); cdecl;
  mesh_color:procedure(Pattern:Pointer; Corner:Cardinal; R,G,B,A:Double); cdecl;
  pattern_source:procedure(Context,Pattern:Pointer); cdecl;
procedure Load;
  procedure Bind(var Target; const Name:string; Required:Boolean=True);
  begin Pointer(Target):=GetProcedureAddress(LibraryHandle,Name); if Required and (Pointer(Target)=nil) then Available:=False; end;
begin
  if Loaded then Exit; Loaded:=True;
  {$IFDEF MSWINDOWS}LibraryHandle:=LoadOptionalLibrary(['libcairo-2.dll','cairo.dll']);
  {$ELSE}{$IFDEF DARWIN}LibraryHandle:=LoadOptionalLibrary(['libcairo.2.dylib','libcairo.dylib']);
  {$ELSE}LibraryHandle:=LoadOptionalLibrary(['libcairo.so.2','libcairo.so']);{$ENDIF}{$ENDIF}
  if LibraryHandle=NilHandle then Exit; Available:=True;
  Bind(surface_create,'cairo_image_surface_create'); Bind(context_create,'cairo_create');
  Bind(context_destroy,'cairo_destroy'); Bind(surface_destroy,'cairo_surface_destroy');
  Bind(new_path,'cairo_new_path'); Bind(close_path,'cairo_close_path'); Bind(stroke_path,'cairo_stroke'); Bind(fill_preserve,'cairo_fill_preserve');
  Bind(save,'cairo_save'); Bind(restore,'cairo_restore'); Bind(paint_all,'cairo_paint');
  Bind(move_to,'cairo_move_to'); Bind(line_to,'cairo_line_to'); Bind(translate,'cairo_translate'); Bind(scale,'cairo_scale');
  Bind(arc,'cairo_arc'); Bind(set_source,'cairo_set_source_rgba'); Bind(set_width,'cairo_set_line_width');
  Bind(rotate,'cairo_rotate'); Bind(set_cap,'cairo_set_line_cap'); Bind(set_join,'cairo_set_line_join'); Bind(set_dash,'cairo_set_dash');
  Bind(set_antialias,'cairo_set_antialias');
  Bind(image_data,'cairo_image_surface_get_data'); Bind(image_stride,'cairo_image_surface_get_stride');
  Bind(surface_flush,'cairo_surface_flush'); Bind(mark_dirty,'cairo_surface_mark_dirty');
  {$IFDEF LCLgtk3}Bind(get_target,'cairo_get_target');{$ENDIF}
  Bind(set_surface,'cairo_set_source_surface'); Bind(image_width,'cairo_image_surface_get_width'); Bind(image_height,'cairo_image_surface_get_height');
  Bind(mesh_create,'cairo_pattern_create_mesh',False); Bind(mesh_begin,'cairo_mesh_pattern_begin_patch',False);
  Bind(mesh_end,'cairo_mesh_pattern_end_patch',False); Bind(mesh_move,'cairo_mesh_pattern_move_to',False);
  Bind(mesh_line,'cairo_mesh_pattern_line_to',False); Bind(mesh_color,'cairo_mesh_pattern_set_corner_color_rgba',False);
  Bind(pattern_destroy,'cairo_pattern_destroy',False); Bind(pattern_source,'cairo_set_source',False);
  MeshAvailable:=Assigned(mesh_create) and Assigned(mesh_begin) and Assigned(mesh_end) and Assigned(mesh_move) and
    Assigned(mesh_line) and Assigned(mesh_color) and Assigned(pattern_destroy) and Assigned(pattern_source);
end;
procedure Color(Context:Pointer; Value:TColor; Alpha:Double);
begin Value:=ColorToRGB(Value); set_source(Context,(Value and 255)/255,((Value shr 8) and 255)/255,((Value shr 16) and 255)/255,Alpha); end;
constructor TDiagramCanvas.Create(Width,Height:Integer; Opaque:Boolean);
var Raw:TRawImage;
begin
  if (Width<1) or (Height<1) or (Int64(Width)*Height>16*1024*1024) then Exit;
  Load;
  if Available then begin
    FSurface:=surface_create(0,Width,Height);
    if (FSurface<>nil) and (image_data(FSurface)<>nil) then FContext:=context_create(FSurface);
  end;
  if FContext=nil then begin
    Raw.Init; Raw.Description.Init_BPP32_R8G8B8A8_BIO_TTB(Width,Height); Raw.CreateData(True);
    FPixels:=TLazIntfImage.Create(Raw,True);
    if Opaque then FillChar(FPixels.PixelData^,Width*Height*4,255);
    FRaster:=TLazCanvas.Create(FPixels); FRaster.DrawingMode:=dmAlphaBlend; Exit;
  end;
  if Opaque then begin set_source(FContext,1,1,1,1); paint_all(FContext); end;
end;
destructor TDiagramCanvas.Destroy;
begin
  FRaster.Free; FPixels.Free;
  if FContext<>nil then context_destroy(FContext);
  if FSurface<>nil then surface_destroy(FSurface);
  inherited Destroy;
end;
function TDiagramCanvas.Ready:Boolean;
begin Result:=(FContext<>nil) or (FRaster<>nil); end;
procedure TDiagramCanvas.BeginPath;
begin
  if FContext<>nil then new_path(FContext)
  else begin FCount:=0; FClosed:=False; FEllipse:=False; end;
end;
procedure TDiagramCanvas.MoveTo(X,Y:Double);
begin
  if FContext<>nil then move_to(FContext,X,Y)
  else begin
    if FCount>0 then LineTo(Low(Integer),Low(Integer));
    LineTo(X,Y);
  end;
end;
procedure TDiagramCanvas.LineTo(X,Y:Double);
begin
  if FContext<>nil then begin line_to(FContext,X,Y); Exit; end;
  if FCount>=Length(FPoints) then SetLength(FPoints,FCount*2+8);
  FPoints[FCount]:=Point(Round(X),Round(Y)); Inc(FCount);
end;
procedure TDiagramCanvas.ClosePath;
begin if FContext<>nil then close_path(FContext) else FClosed:=True; end;
procedure TDiagramCanvas.Ellipse(X,Y,RX,RY:Double);
begin
  if FContext=nil then begin
    FEllipse:=True; LineTo(X-RX,Y-RY); LineTo(X+RX,Y+RY); Exit;
  end;
  save(FContext); translate(FContext,X,Y); scale(FContext,Max(1e-8,RX),Max(1e-8,RY)); arc(FContext,0,0,1,0,2*Pi); restore(FContext);
end;
procedure TDiagramCanvas.PaintPath(Stroke,Fill:TColor; Width,Opacity:Double; Dashed:Boolean);
var A,I:Integer;
  function Ink(Value:TColor):TFPColor;
  begin Result:=TColorToFPColor(ColorToRGB(Value)); Result.Alpha:=Round(EnsureRange(Opacity,0,1)*65535); end;
begin
  if (Opacity<=0) or (FCount<2) or ((Fill=clNone) and ((Stroke=clNone) or (Width<=0))) then Exit;
  FRaster.Pen.Style:=FPCanvas.psClear; FRaster.Brush.Style:=FPCanvas.bsClear;
  if (Stroke<>clNone) and (Width>0) then begin
    if Dashed then FRaster.Pen.Style:=FPCanvas.psDash else FRaster.Pen.Style:=FPCanvas.psSolid;
    FRaster.Pen.Width:=EnsureRange(Round(Width),1,256); FRaster.Pen.FPColor:=Ink(Stroke);
  end;
  if Fill<>clNone then begin FRaster.Brush.Style:=FPCanvas.bsSolid; FRaster.Brush.FPColor:=Ink(Fill); end;
  if FEllipse then begin
    FRaster.Ellipse(FPoints[0].X,FPoints[0].Y,FPoints[1].X,FPoints[1].Y); Exit;
  end;
  A:=0;
  for I:=0 to FCount do if (I=FCount) or (FPoints[I].X=Low(Integer)) then begin
    if I>A+1 then begin
      if FClosed or (Fill<>clNone) then FRaster.Polygon(FPoints[A..I-1])
      else FRaster.Polyline(FPoints[A..I-1]);
    end;
    A:=I+1;
  end;
end;
procedure TDiagramCanvas.Paint(Stroke,Fill:TColor; Width:Double; const Dash:array of Double; Opacity:Double; Cap:Integer; Join:Integer);
begin
  if FRaster<>nil then begin PaintPath(Stroke,Fill,Width,Opacity,Length(Dash)>0); Exit; end;
  if Fill<>clNone then begin Color(FContext,Fill,Opacity); fill_preserve(FContext); end;
  if (Stroke<>clNone) and (Width>0) then begin
    Color(FContext,Stroke,Opacity); set_width(FContext,Width); set_cap(FContext,Cap); set_join(FContext,Join);
    if Length(Dash)>0 then set_dash(FContext,@Dash[0],Length(Dash),0) else set_dash(FContext,nil,0,0);
    stroke_path(FContext);
  end else new_path(FContext);
end;
{$IFDEF LCLgtk3}
function DiagramBitmapData(Bitmap:TBitmap; out Data:PByte; out Stride:Integer):Boolean;
var DC:TGtk3DeviceContext; Surface:Pointer;
begin
  Result:=False; Load; if not Available then Exit;
  DC:=TGtk3DeviceContext(Bitmap.Canvas.Handle); if (DC=nil) or (DC.pcr=nil) then Exit;
  Surface:=get_target(DC.pcr); if Surface=nil then Exit;
  surface_flush(Surface); Data:=image_data(Surface); Stride:=image_stride(Surface);
  Result:=(Data<>nil) and (Stride>=Bitmap.Width*4) and
    (image_width(Surface)>=Bitmap.Width) and (image_height(Surface)>=Bitmap.Height);
end;
{$ENDIF}
procedure TDiagramCanvas.PaintImage(Data:PLongWord; W,H:Integer; X,Y,Angle:Double);
var C,S,CX,CY,RX,RY:Double; I,J,U,V,A:Integer; Pixel:LongWord; Ink:TFPColor;
begin
  SinCos(Angle,S,C);
  CX:=X+(C*W-S*H)/2; CY:=Y+(S*W+C*H)/2;
  RX:=(Abs(C)*W+Abs(S)*H)/2; RY:=(Abs(S)*W+Abs(C)*H)/2;
  for J:=Max(0,Floor(CY-RY)) to Min(FPixels.Height,Ceil(CY+RY))-1 do
    for I:=Max(0,Floor(CX-RX)) to Min(FPixels.Width,Ceil(CX+RX))-1 do begin
      U:=Floor((I+0.5-X)*C+(J+0.5-Y)*S); V:=Floor((J+0.5-Y)*C-(I+0.5-X)*S);
      if (U<0) or (V<0) or (U>=W) or (V>=H) then Continue;
      Pixel:=Data[V*W+U]; A:=Pixel shr 24; if A=0 then Continue;
      Ink.Alpha:=A*257;
      Ink.Red:=((Pixel shr 16) and 255)*65535 div A;
      Ink.Green:=((Pixel shr 8) and 255)*65535 div A;
      Ink.Blue:=(Pixel and 255)*65535 div A;
      FRaster.DrawPixel(I,J,Ink);
    end;
end;
function TDiagramCanvas.Image(Bitmap:TBitmap; X,Y,Angle:Double; Dark:TBitmap):Boolean;
var Surface:Pointer; W,H,Stride:Integer; Data:PByte; Buffer:TBytes;
  function Transfer(Source:TBitmap; Last:Boolean):Boolean;
  var I,J,R,G,B,M:Integer; Target:PLongWord;
    {$IFDEF LCLgtk3}Row:PLongWord; Input:PByte; Pitch:Integer;
    {$ELSE}Pixels:TLazIntfImage; C:TFPColor;{$ENDIF}
  begin
    Result:=False; if (Source.Width<>W) or (Source.Height<>H) then Exit;
    {$IFDEF LCLgtk3}
    if not DiagramBitmapData(Source,Input,Pitch) then Exit;
    {$ELSE}
    Pixels:=Source.CreateIntfImage; try
    {$ENDIF}
    for J:=0 to H-1 do begin
      Target:=PLongWord(Data+J*Stride);
      {$IFDEF LCLgtk3}Row:=PLongWord(Input+J*Pitch);{$ENDIF}
      for I:=0 to W-1 do begin
        {$IFDEF LCLgtk3}
        R:=(Row^ shr 16) and 255; G:=(Row^ shr 8) and 255; B:=Row^ and 255; Inc(Row);
        {$ELSE}
        C:=Pixels.Colors[I,J]; R:=C.Red shr 8; G:=C.Green shr 8; B:=C.Blue shr 8;
        {$ENDIF}
        if not Last then M:=255
        else if Dark=nil then begin
          M:=Min(R,Min(G,B)); Dec(R,M); Dec(G,M); Dec(B,M);
        end else begin
          { On two backdrops their difference gives the uncovered part of the pixel. }
          M:=Min(Integer(Target^ shr 16)-R,Min(Integer((Target^ shr 8) and 255)-G,Integer(Target^ and 255)-B));
          M:=Max(0,M);
        end;
        Target^:=(LongWord(255-M) shl 24) or (R shl 16) or (G shl 8) or B;
        Inc(Target);
      end;
    end;
    {$IFNDEF LCLgtk3}finally Pixels.Free; end;{$ENDIF}
    Result:=True;
  end;
begin
  Result:=False; if (Bitmap=nil) or not Ready then Exit;
  W:=Bitmap.Width; H:=Bitmap.Height; Surface:=nil;
  if (W<1) or (H<1) or (Int64(W)*H>4*1024*1024) then Exit;
  if FRaster<>nil then begin
    Stride:=W*4; SetLength(Buffer,Stride*H); Data:=@Buffer[0];
  end else begin
    Surface:=surface_create(0,W,H); if Surface=nil then Exit;
    surface_flush(Surface); Data:=image_data(Surface); Stride:=image_stride(Surface);
  end;
  try
    if (Data=nil) or (Stride<W*4) or not Transfer(Bitmap,Dark=nil) then Exit;
    if (Dark<>nil) and not Transfer(Dark,True) then Exit;
    if Abs(Angle)<1e-9 then begin X:=Round(X); Y:=Round(Y); end;
    if FRaster<>nil then begin PaintImage(PLongWord(Data),W,H,X,Y,Angle); Exit(True); end;
    mark_dirty(Surface);
    save(FContext); translate(FContext,X,Y); rotate(FContext,Angle);
    set_surface(FContext,Surface,0,0); paint_all(FContext); restore(FContext); Result:=True;
  finally
    if Surface<>nil then surface_destroy(Surface);
  end;
end;
function TDiagramCanvas.MeshPatch(const Coordinates:array of Double; const Colors:array of TColor; Opacity:Double):Boolean;
var Pattern:Pointer; I:Integer; C:TColor;
  function Blend(const A,B:TFPColor; T:Double):TFPColor; inline;
  begin
    Result.Alpha:=A.Alpha;
    Result.Red:=Round(A.Red+(Integer(B.Red)-A.Red)*T);
    Result.Green:=Round(A.Green+(Integer(B.Green)-A.Green)*T);
    Result.Blue:=Round(A.Blue+(Integer(B.Blue)-A.Blue)*T);
  end;
  procedure Shade;
  var V:array[0..3] of TFPColor; A,B,X,Y:Integer; L,R,Top,Bottom,H,K,T:Double; First,Last:TFPColor;
  begin
    Top:=Coordinates[1]; Bottom:=Top;
    for A:=0 to 3 do begin
      V[A]:=TColorToFPColor(ColorToRGB(Colors[A])); V[A].Alpha:=Round(EnsureRange(Opacity,0,1)*65535);
      Top:=Min(Top,Coordinates[2*A+1]); Bottom:=Max(Bottom,Coordinates[2*A+1]);
    end;
    { Interpolate the two edge colors at each scan line, then across it.
      Half-open intervals give adjacent patches a single shared edge. }
    for Y:=Max(0,Ceil(Top-0.5)) to Min(FPixels.Height,Ceil(Bottom-0.5))-1 do begin
      H:=Y+0.5; L:=MaxDouble; R:=-MaxDouble;
      for A:=0 to 3 do begin
        B:=(A+1) mod 4;
        if (H>=Coordinates[2*A+1])=(H>=Coordinates[2*B+1]) then Continue;
        T:=(H-Coordinates[2*A+1])/(Coordinates[2*B+1]-Coordinates[2*A+1]);
        K:=Coordinates[2*A]+(Coordinates[2*B]-Coordinates[2*A])*T;
        if K<L then begin L:=K; First:=Blend(V[A],V[B],T); end;
        if K>R then begin R:=K; Last:=Blend(V[A],V[B],T); end;
      end;
      if R<=L then Continue;
      for X:=Max(0,Ceil(L-0.5)) to Min(FPixels.Width,Ceil(R-0.5))-1 do
        FRaster.DrawPixel(X,Y,Blend(First,Last,(X+0.5-L)/(R-L)));
    end;
  end;
begin
  Result:=False; if (Length(Coordinates)<>8) or (Length(Colors)<>4) then Exit;
  if FRaster<>nil then begin Shade; Exit(True); end;
  if (FContext=nil) or not MeshAvailable then Exit;
  Pattern:=mesh_create(); if Pattern=nil then Exit;
  try
    mesh_begin(Pattern); mesh_move(Pattern,Coordinates[0],Coordinates[1]);
    for I:=1 to 3 do mesh_line(Pattern,Coordinates[2*I],Coordinates[2*I+1]);
    for I:=0 to 3 do begin
      C:=ColorToRGB(Colors[I]); mesh_color(Pattern,I,(C and 255)/255,((C shr 8) and 255)/255,((C shr 16) and 255)/255,Opacity);
    end;
    mesh_end(Pattern); save(FContext); pattern_source(FContext,Pattern);
    { Adjacent patches share pixel ownership, avoiding pale antialias seams. }
    set_antialias(FContext,1); fill_preserve(FContext); restore(FContext); Result:=True;
  finally pattern_destroy(Pattern); end;
end;
function TDiagramCanvas.Finish(Picture:TPicture):Boolean;
var Raw:TRawImage;
begin
  if not Ready or (Picture=nil) then Exit(False);
  if FPixels<>nil then begin
    FPixels.GetRawImage(Raw,True);
    try
      Picture.Bitmap.LoadFromRawImage(Raw,True); Raw.Data:=nil;
    finally Raw.FreeData; end;
    Exit(True);
  end;
  surface_flush(FSurface);
  Result:=LoadARGBPicture(image_data(FSurface),image_stride(FSurface),image_width(FSurface),image_height(FSurface),Picture);
end;
finalization
  if LibraryHandle<>NilHandle then UnloadLibrary(LibraryHandle);
end.
