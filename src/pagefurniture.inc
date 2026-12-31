{ SPDX-License-Identifier: GPL-3.0-or-later }
destructor TNativePage.Destroy;
begin ReleaseRenderCache; inherited; end;
procedure TNativePage.ReleaseRenderCache;
var I:Integer;
begin for I:=0 to High(FRows) do begin FreeAndNil(FRows[I]); FreeAndNil(FTrees[I]); end; end;
procedure TNativePage.Configure(const Preamble,Directory,Engine:string; Registry:TMacroRegistry;
  const Style:TPageFurniture; Scale:Double; TextLeft,TextTop,TextWidth,TextHeight:Integer; Rotated:Boolean);
var I:Integer; Rebuild:Boolean;
begin
  Rebuild:=(FPreamble<>Preamble) or (FDirectory<>Directory) or (FEngine<>Engine) or (FScale<>Scale) or (FWidth<>TextWidth);
  for I:=0 to 2 do Rebuild:=Rebuild or (FStyle.Header[I]<>Style.Header[I]) or (FStyle.Footer[I]<>Style.Footer[I]);
  if Rebuild then ReleaseRenderCache;
  FRotated:=Rotated; FStyle:=Style; FScale:=Scale; FRegistry:=Registry; FPreamble:=Preamble; FDirectory:=Directory; FEngine:=Engine;
  FLeft:=TextLeft; FTop:=TextTop; FWidth:=TextWidth; FBody:=TextHeight;
  Invalidate;
end;
procedure TNativePage.DrawRow(Target:TCanvas; Index,Baseline:Integer; Offset:TPoint);
var Points,Size,X,Base:Integer; Ink:TRect; Box:TDraftBox; I:Integer; TextSource:string;
  procedure PaintRotated;
  var Snapshot:TBitmap; Original,Turned:TLazIntfImage; A,B:Integer; Dest,Clip:TRect;
  begin
    { pdflscape rotates the sheet while lscape rotates the body back.
      Only the ink of a header or footer needs a quarter turn. }
    InflateRect(Ink,2,2);
    Dest.Left:=Offset.X+Width-Baseline+Base-Ink.Bottom; Dest.Top:=Offset.Y+X+Ink.Left;
    Dest.Right:=Dest.Left+Ink.Height; Dest.Bottom:=Dest.Top+Ink.Width;
    if not IntersectRect(Clip,Dest,Target.ClipRect) then Exit;
    Inc(Ink.Left,Clip.Top-Dest.Top); Dec(Ink.Bottom,Clip.Left-Dest.Left);
    Ink.Right:=Ink.Left+Clip.Height; Ink.Top:=Ink.Bottom-Clip.Width;
    Snapshot:=TBitmap.Create; Original:=nil; Turned:=nil;
    try
      Snapshot.SetSize(Ink.Width,Ink.Height);
      Snapshot.Canvas.Brush.Color:=PaperColor; Snapshot.Canvas.FillRect(Rect(0,0,Ink.Width,Ink.Height));
      FRows[Index].Paint(Snapshot.Canvas,nil,nil,-Ink.Left,-Ink.Top);
      Original:=Snapshot.CreateIntfImage;
      Turned:=TLazIntfImage.Create(Ink.Height,Ink.Width,[riqfRGB]);
      for B:=0 to Ink.Height-1 do for A:=0 to Ink.Width-1 do
        Turned.Colors[Ink.Height-1-B,A]:=Original.Colors[A,B];
      Snapshot.LoadFromIntfImage(Turned); Target.Draw(Clip.Left,Clip.Top,Snapshot);
    finally Turned.Free; Original.Free; Snapshot.Free; end;
  end;
begin
  if Index<3 then TextSource:=FStyle.Header[Index] else TextSource:=FStyle.Footer[Index-3];
  if TextSource='' then Exit;
  if FRows[Index]=nil then begin
    FRows[Index]:=TParagraphDraft.Create; FTrees[Index]:=ParseParagraph(TextSource,FRegistry);
    FRows[Index].Macros:=FRegistry; FRows[Index].HeadingContext:=FPreamble; FRows[Index].Directory:=FDirectory;
    FRows[Index].TeXEngine:=FEngine; FRows[Index].HideEditingMarks:=True; FRows[Index].SuppressParagraphIndent:=True;
    Points:=DocumentFontPoints(FPreamble); FRows[Index].DocumentFontSize:=Points;
    Size:=Max(1,Round(Points*120*FScale/Max(1,Target.Font.PixelsPerInch)));
    FRows[Index].Layout(Target,FTrees[Index],FWidth+20,True,Size,nil,TextSource,FScale,Points*120*FScale/72.27);
  end;
  Ink:=FRows[Index].ContentInkBounds; X:=FLeft-Ink.Left;
  case Index mod 3 of 1:Inc(X,(FWidth-Ink.Width) div 2); 2:Inc(X,FWidth-Ink.Width); end;
  Base:=MaxInt;
  for I:=0 to FRows[Index].RootBox.Children.Count-1 do begin
    Box:=TDraftBox(FRows[Index].RootBox.Children[I]);
    if (Box.H>0) and ((Box.Text<>'') or (Box.Children.Count>0)) then Base:=Min(Base,Box.Y+Box.Baseline);
  end;
  if Base=MaxInt then Base:=Ink.Bottom;
  if FRotated then PaintRotated
  else FRows[Index].Paint(Target,nil,nil,X+Offset.X,Offset.Y+Baseline-Base);
end;
procedure TNativePage.Paint;
begin
  Canvas.Brush.Style:=bsSolid; Canvas.Brush.Color:=PaperColor; Canvas.FillRect(ClientRect);
  PaintFurniture(Canvas,Point(0,0));
end;
procedure TNativePage.PaintFurniture(Target:TCanvas; Offset:TPoint);
var I,Y,Size:Integer; Points:Double;
  procedure Rule(LineWidth:Double);
  begin
    if LineWidth<=0 then Exit;
    Target.Pen.Color:=InkColor; Target.Pen.Style:=psSolid;
    Target.Pen.Width:=Max(1,Round(LineWidth*Points));
    if FRotated then Target.Line(Offset.X+Width-Y,Offset.Y+FLeft,Offset.X+Width-Y,Offset.Y+FLeft+FWidth)
    else Target.Line(Offset.X+FLeft,Offset.Y+Y,Offset.X+FLeft+FWidth,Offset.Y+Y);
  end;
begin
  if FScale<=0 then Exit; Points:=120*FScale/72.27; Size:=DocumentFontPoints(FPreamble);
  if FRuleWidth>0 then begin
    Target.Pen.Color:=InkColor; Target.Pen.Style:=psSolid; Target.Pen.Width:=FRuleWidth;
    I:=Offset.X+FLeft+FWidth div 2;
    Target.Line(I,Offset.Y+FTop+FRuleInset,I,Offset.Y+FTop+FBody); Target.Pen.Width:=1;
  end;
  Y:=FTop-Round(FStyle.HeadSep*Points);
  for I:=0 to 2 do DrawRow(Target,I,Y-Round(0.3*Size*Points),Offset);
  Rule(FStyle.HeadRule);
  Y:=FTop+FBody+Round(FStyle.FootSkip*Points);
  for I:=3 to 5 do DrawRow(Target,I,Y,Offset);
  Dec(Y,Round(Size*1.2*Points)); Rule(FStyle.FootRule);
  Target.Pen.Width:=1;
end;
