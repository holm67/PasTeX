program SymbolMetrics;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
uses Classes, SysUtils, TeXMacros, TeXFontData, TeXFontFeatures, TeXPackageSources;

var Registry:TMacroRegistry; Names:TStringList; Command,Name,Family:string; Info:TMacroInfo; Code,Count:Integer;
begin
  Registry:=TMacroRegistry.Create; Names:=TStringList.Create;
  try
    if ParamCount=1 then begin
      Names.CaseSensitive:=True; Names.NameValueSeparator:=#9;
      FontFeatureRules(ReadTeXSource(ParamStr(1)),Names);
      if Names.Count<100 then raise Exception.Create('Incomplete fontspec features');
      Write(Names.Text); Exit;
    end;
    Registry.Load('\usepackage{wasysym}',GetCurrentDir);
    Registry.Names(Names); Count:=0;
    for Command in Names do begin
      Name:=Copy(Command,2,MaxInt);
      Info:=Registry.Find(Name);
      if (Info=nil) or (ExtractFileName(Info.PackageSource)<>'wasysym.sty') or (Info.ArgCount<>0) then Continue;
      if Name='Square' then Info:=Registry.Find('Box');
      if (Info<>nil) and ((Info.GlyphPlan<>'') or (Info.GlyphFont<>'')) then
        WriteLn(Name,#9,Info.GlyphFont,#9,Info.GlyphCode,#9,Info.SymbolClass,#9,Info.GlyphPlan,#9,Info.MathGlyphPlan)
      else if (Name='astrosun') and TeXSymbol('\odot',Family,Code) then
        WriteLn(Name,#9,TeXOpticalFont(Family,10),#9,Code,#9,'\mathord',#9,#9)
      else Continue;
      Inc(Count);
    end;
    if Count<140 then raise Exception.Create('Incomplete wasysym font metrics');
  finally Names.Free; Registry.Free; end;
end.
