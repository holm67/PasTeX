program SymbolMetrics;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
uses Classes, SysUtils, TeXMacros, TeXFontData, TeXFontFeatures, TeXPackageSources;

var Registry:TMacroRegistry; Names:TStringList; Command,Name,Family,PackageName:string;
    Info:TMacroInfo; Code,Count,Minimum:Integer;
begin
  Registry:=TMacroRegistry.Create; Names:=TStringList.Create;
  try
    PackageName:=ParamStr(1);
    if PackageName='stmaryrd' then Minimum:=105
    else if PackageName='wasysym' then Minimum:=140
    else begin
      Names.CaseSensitive:=True; Names.NameValueSeparator:=#9;
      FontFeatureRules(ReadTeXSource(ParamStr(1)),Names);
      if Names.Count<100 then raise Exception.Create('Incomplete fontspec features');
      Write(Names.Text); Exit;
    end;
    Registry.Load('\usepackage{'+PackageName+'}',GetCurrentDir);
    Registry.Names(Names); Count:=0;
    for Command in Names do begin
      Name:=Copy(Command,2,MaxInt);
      Info:=Registry.Find(Name);
      if (Info=nil) or (ExtractFileName(Info.PackageSource)<>PackageName+'.sty') or (Info.ArgCount<>0) then Continue;
      if Name='Square' then Info:=Registry.Find('Box');
      if (Info<>nil) and ((Info.GlyphPlan<>'') or (Info.GlyphFont<>'')) then begin
        Write(Name,#9,Info.GlyphFont,#9,Info.GlyphCode,#9,Info.SymbolClass,#9,Info.GlyphPlan,#9,Info.MathGlyphPlan);
        if Info.DelimiterFont<>'' then Write(#9,Info.DelimiterFont,#9,Info.DelimiterCode);
        WriteLn;
      end else if (Name='astrosun') and TeXSymbol('\odot',Family,Code) then
        WriteLn(Name,#9,TeXOpticalFont(Family,10),#9,Code,#9,'\mathord',#9,#9)
      else Continue;
      Inc(Count);
    end;
    if Count<Minimum then raise Exception.Create('Incomplete '+PackageName+' font metrics');
  finally Names.Free; Registry.Free; end;
end.
